import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../data/brag_repository.dart' show NotificationSource;
import '../models.dart';
import 'goong_ride_map.dart' show MapViewport;
import 'theme.dart';

void showFailure(BuildContext context, Object error) {
  final text = error is AppFailure
      ? error.message
      : 'Không thể hoàn tất thao tác. Vui lòng thử lại.';
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text), backgroundColor: danger));
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String message, {
  String action = 'Xác nhận',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => PointerInterceptor(
        child: AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Quay lại'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ),
    ) ??
    false;

/// The Brag mark: a lowercase "b" drawn as a trip. The stem starts at a
/// pickup ring and runs down into the bowl, which circles the drop-off.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Brag',
    image: true,
    child: CustomPaint(
      size: Size.square(size),
      painter: const BrandMarkPainter(),
    ),
  );
}

class BrandMarkPainter extends CustomPainter {
  const BrandMarkPainter({this.tile = true, this.color});

  /// Draws the green rounded tile behind the glyph.
  final bool tile;

  /// The glyph colour: white on the tile, brand green without it.
  final Color? color;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 100 x 100 grid.
    canvas.scale(size.width / 100, size.height / 100);
    if (tile) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 0, 100, 100),
          const Radius.circular(28),
        ),
        Paint()
          ..shader = brandGradient.createShader(
            const Rect.fromLTWH(0, 0, 100, 100),
          ),
      );
    }
    final glyph = color ?? (tile ? Colors.white : brandGreen);
    final stroke = Paint()
      ..color = glyph
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round;
    // Stem, then the bowl.
    canvas.drawLine(
      const Offset(35, 33),
      const Offset(35, 61),
      Paint()
        ..color = glyph
        ..strokeWidth = 11,
    );
    canvas.drawCircle(const Offset(50.5, 61), 15.5, stroke);
    // Pickup ring at the top of the stem.
    canvas.drawCircle(
      const Offset(35, 25),
      7.25,
      Paint()
        ..color = glyph
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5,
    );
    // Drop-off point inside the bowl.
    canvas.drawCircle(const Offset(50.5, 61), 4.5, Paint()..color = glyph);
  }

  @override
  bool shouldRepaint(BrandMarkPainter oldDelegate) =>
      oldDelegate.tile != tile || oldDelegate.color != color;
}

const brandGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF0FA676), brandGreen],
);

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      BrandMark(size: 30),
      SizedBox(width: 8),
      Text(
        'brag',
        style: TextStyle(
          color: ink,
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -1,
        ),
      ),
    ],
  );
}

class BragPage extends ConsumerWidget {
  const BragPage({
    super.key,
    required this.title,
    required this.child,
    this.bottom,
    this.adaptiveNavigation = false,
    this.logout = true,
  });
  final String title;
  final Widget child;
  final Widget? bottom;
  final bool adaptiveNavigation;
  final bool logout;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide =
        adaptiveNavigation &&
        bottom != null &&
        MediaQuery.sizeOf(context).width >= 1024;
    return Scaffold(
      appBar: AppBar(
        shape: const Border(bottom: BorderSide(color: line)),
        title: title.isEmpty
            ? const Brand()
            : Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
        actions: [
          if (title == 'Xe ghép')
            IconButton(
              tooltip: 'Về trang chính',
              onPressed: () => context.go('/login'),
              icon: const Icon(Icons.home_outlined),
            )
          else
            IconButton(
              tooltip: 'Xe ghép',
              icon: const Icon(Icons.groups_outlined),
              onPressed: () => context.go('/carpool'),
            ),
          if (logout && ref.watch(sessionProvider) != null)
            IconButton(
              tooltip: 'Đăng xuất',
              icon: const Icon(Icons.logout_rounded),
              onPressed: () async {
                if (await confirm(
                  context,
                  'Đăng xuất?',
                  'Bạn muốn đăng xuất khỏi tài khoản hiện tại?',
                )) {
                  await ref.read(sessionProvider.notifier).logout();
                }
              },
            ),
        ],
      ),
      body: SafeArea(
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  bottom!,
                  const VerticalDivider(width: 1),
                  Expanded(child: child),
                ],
              )
            : child,
      ),
      bottomNavigationBar: bottom == null || wide
          ? null
          : SafeArea(child: bottom!),
    );
  }
}

/// A grouped block of content. Soft-filled by default; [outlined] keeps the
/// white, bordered look for list pages on the grey canvas.
class Surface extends StatelessWidget {
  const Surface({
    super.key,
    required this.child,
    this.padding = 16,
    this.outlined = false,
  });
  final Widget child;
  final double padding;
  final bool outlined;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(
      color: outlined ? Colors.white : softFill,
      borderRadius: BorderRadius.circular(radiusCard),
      border: outlined ? Border.all(color: line) : null,
    ),
    child: Material(color: Colors.transparent, child: child),
  );
}

class ActionButton extends StatefulWidget {
  const ActionButton({
    super.key,
    required this.label,
    this.onPressed,
    this.secondary = false,
    this.destructive = false,
    this.icon,
  });
  final String label;
  final Future<void> Function()? onPressed;
  final bool secondary, destructive;
  final IconData? icon;
  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    Future<void> run() async {
      setState(() => busy = true);
      try {
        await widget.onPressed!();
      } catch (e) {
        if (context.mounted) showFailure(context, e);
      } finally {
        if (mounted) setState(() => busy = false);
      }
    }

    final content = busy
        ? SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              color: widget.secondary ? ink : Colors.white,
              strokeWidth: 2,
              semanticsLabel: 'Đang xử lý',
            ),
          )
        : widget.icon == null
        ? Text(widget.label, textAlign: TextAlign.center)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 20),
              const SizedBox(width: 8),
              Flexible(child: Text(widget.label, textAlign: TextAlign.center)),
            ],
          );
    return SizedBox(
      width: double.infinity,
      child: widget.secondary
          ? OutlinedButton(
              onPressed: busy || widget.onPressed == null ? null : run,
              style: widget.destructive
                  ? OutlinedButton.styleFrom(
                      foregroundColor: danger,
                      side: const BorderSide(color: danger),
                    )
                  : null,
              child: content,
            )
          : FilledButton(
              onPressed: busy || widget.onPressed == null ? null : run,
              child: content,
            ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(
    this.text, {
    super.key,
    this.warning = false,
    this.error = false,
    this.neutral = false,
  });
  final String text;
  final bool warning, error, neutral;
  @override
  Widget build(BuildContext context) {
    final color = neutral
        ? muted
        : error
        ? danger
        : warning
        ? const Color(0xFF92400E)
        : brandGreen;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class RouteSummary extends StatelessWidget {
  const RouteSummary({super.key, required this.from, required this.to});
  final Place from, to;
  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: SizedBox(
            width: 16,
            child: Column(
              children: [
                _RouteDot(color: brandGreen),
                Expanded(
                  child: VerticalDivider(width: 16, thickness: 2, color: line),
                ),
                _RouteDot(color: ink, square: true),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _point('Điểm đón', from.meetingLabel),
              const SizedBox(height: 14),
              _point('Điểm đến', to.meetingLabel),
            ],
          ),
        ),
      ],
    ),
  );
  Widget _point(String title, String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontSize: 12, color: muted)),
      Text(
        label,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ],
  );
}

class _RouteDot extends StatelessWidget {
  const _RouteDot({required this.color, this.square = false});
  final Color color;
  final bool square;
  @override
  Widget build(BuildContext context) => Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(
      color: color,
      shape: square ? BoxShape.rectangle : BoxShape.circle,
      borderRadius: square ? BorderRadius.circular(3) : null,
      border: Border.all(color: Colors.white, width: 2),
      boxShadow: [
        BoxShadow(color: color.withValues(alpha: .35), blurRadius: 3),
      ],
    ),
  );
}

class FareCard extends StatelessWidget {
  const FareCard(
    this.estimate, {
    super.key,
    this.showDistance = true,
    this.footer,
  });
  final FareEstimate estimate;
  final bool showDistance;
  final Widget? footer;
  @override
  Widget build(BuildContext context) => Surface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Cước ước tính · ${estimate.vehicleType.label}',
          style: const TextStyle(color: muted, fontSize: 13),
        ),
        Text(
          money(estimate.fare),
          style: const TextStyle(
            color: ink,
            fontSize: 30,
            letterSpacing: -1,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (showDistance) ...[
          const SizedBox(height: 4),
          Text(
            'Quãng đường khoảng ${km(estimate.km)}',
            style: const TextStyle(color: muted),
          ),
        ],
        if (footer case final details?) ...[const Divider(height: 24), details],
      ],
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState(
    this.title,
    this.message, {
    super.key,
    this.icon = Icons.route_rounded,
    this.action,
  });
  final String title, message;
  final IconData icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 32, color: muted),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted),
        ),
        if (action != null) ...[const SizedBox(height: 24), action!],
      ],
    ),
  );
}

/// An accessible route field: selection changes which map point is edited.
class RoutePointButton extends StatelessWidget {
  const RoutePointButton({
    super.key,
    required this.label,
    required this.place,
    required this.selected,
    required this.icon,
    required this.onPressed,
  });
  final String label;
  final Place place;
  final bool selected;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected ? brandTint : softFill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusControl),
        side: selected ? const BorderSide(color: brandGreen) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: icon == Icons.radio_button_checked ? brandGreen : ink,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(fontSize: 12, color: muted),
                      ),
                      Text(
                        place.meetingLabel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.edit_outlined, size: 16, color: muted),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class MapPanel extends StatelessWidget {
  const MapPanel({
    super.key,
    required this.map,
    required this.panel,
    this.mapHeight,
    this.mapHeader,
    this.footer,
  });
  final Widget map, panel;
  final Widget? mapHeader, footer;
  final double? mapHeight;

  Widget _withFooter(Widget content) => footer == null
      ? content
      : Column(
          children: [
            Expanded(child: content),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: line)),
              ),
              child: footer,
            ),
          ],
        );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final sheet = Padding(
        padding: EdgeInsets.all(mapHeader == null ? 24 : 16),
        child: panel,
      );
      final header = mapHeader == null
          ? const SizedBox.shrink()
          : Padding(padding: const EdgeInsets.all(16), child: mapHeader);
      if (c.maxWidth >= 700) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 400,
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(right: BorderSide(color: line)),
              ),
              child: _withFooter(
                SingleChildScrollView(child: Column(children: [header, sheet])),
              ),
            ),
            Expanded(child: map),
          ],
        );
      }
      return _withFooter(
        CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: header),
            SliverToBoxAdapter(
              child: SizedBox(
                height: math.min(
                  mapHeight ?? 310,
                  math.max(160, c.maxHeight * .4),
                ),
                child: map,
              ),
            ),
            SliverToBoxAdapter(
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: line)),
                ),
                child: sheet,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: muted)),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

class TripProgress extends StatelessWidget {
  const TripProgress(this.status, {super.key});
  final RideStatus status;
  @override
  Widget build(BuildContext context) {
    final index = switch (status) {
      RideStatus.accepted || RideStatus.arrived => 1,
      RideStatus.inProgress => 2,
      RideStatus.completed => 3,
      _ => 0,
    };
    return Semantics(
      label: status.label,
      child: Row(
        children: List.generate(
          3,
          (i) => Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                children: [
                  LinearProgressIndicator(
                    value: i < index ? 1 : 0,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(3),
                    color: brandGreen,
                    backgroundColor: line,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    [
                      status == RideStatus.arrived ? 'Đã đến' : 'Đến đón',
                      'Đang đi',
                      'Hoàn thành',
                    ][i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: i < index ? brandGreen : muted,
                      fontWeight: i == index - 1
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String? requiredField(String? text) =>
    text == null || text.trim().isEmpty ? 'Vui lòng nhập thông tin' : null;
String? emailValidator(String? text) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text?.trim() ?? '')
    ? null
    : 'Email không hợp lệ';
String? phoneValidator(String? text) => RegExp(r'^0\d{9}$').hasMatch(text ?? '')
    ? null
    : 'Nhập số điện thoại 10 chữ số, bắt đầu bằng 0';
String? passwordValidator(String? text) =>
    (text?.length ?? 0) >= 8 ? null : 'Mật khẩu cần ít nhất 8 ký tự';

String km(double value) =>
    '${value.toStringAsFixed(1).replaceAll('.', ',')} km';

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  if (parts.isEmpty) return '?';
  final last = parts.last.characters.first;
  return parts.length == 1
      ? last.toUpperCase()
      : '${parts.first.characters.first}$last'.toUpperCase();
}

/// Opens the dialer (or messages when [sms]) for [phone].
Future<void> contactPhone(String phone, {bool sms = false}) async {
  final uri = Uri(scheme: sms ? 'sms' : 'tel', path: phone);
  if (!await launchUrl(uri)) {
    throw AppFailure(
      sms ? 'Không mở được ứng dụng tin nhắn.' : 'Không mở được cuộc gọi.',
    );
  }
}

/// Opens the carpool screens (TV4), which sign in against the real backend
/// separately from the ride-hailing session.
class CarpoolShortcut extends StatelessWidget {
  const CarpoolShortcut({
    super.key,
    required this.title,
    required this.subtitle,
    this.compact = false,
  });
  final String title, subtitle;
  final bool compact;
  @override
  Widget build(BuildContext context) => compact
      ? Tooltip(
          message: subtitle,
          child: TextButton.icon(
            onPressed: () => context.go('/carpool'),
            icon: const Icon(Icons.groups_rounded, size: 21),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            label: Text(title, textAlign: TextAlign.center),
          ),
        )
      : ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const CircleAvatar(
            backgroundColor: brandTint,
            child: Icon(Icons.groups_outlined, color: brandGreen),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded, color: muted),
          onTap: () => context.go('/carpool'),
        );
}

/// A round, white control that floats over the map.
class MapCircleButton extends StatelessWidget {
  const MapCircleButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    this.icon,
    this.child,
  });
  final String tooltip;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Widget? child;
  @override
  Widget build(BuildContext context) => PointerInterceptor(
    child: Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: Colors.black26,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox.square(
            dimension: 48,
            child: Center(child: child ?? Icon(icon, color: ink)),
          ),
        ),
      ),
    ),
  );
}

/// Opens the notification centre; the badge shows the unread count (FR-30).
/// Hidden for admins (nothing is addressed to them) and for repositories
/// without notifications.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(dataProvider).repo;
    final user = ref.watch(sessionProvider);
    if (repo is! NotificationSource ||
        user == null ||
        user.role == AppRole.admin) {
      return const SizedBox.shrink();
    }
    final unread = (repo as NotificationSource).unreadCount;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: MapCircleButton(
        tooltip: unread == 0 ? 'Thông báo' : 'Thông báo, $unread chưa đọc',
        onPressed: () => context.push('/${user.role.name}/notifications'),
        child: Badge(
          isLabelVisible: unread > 0,
          label: Text(unread > 99 ? '99+' : '$unread'),
          backgroundColor: danger,
          child: const Icon(Icons.notifications_none_rounded, color: ink),
        ),
      ),
    );
  }
}

/// The signed-in account: opens a sheet with the profile and sign-out.
class AccountButton extends ConsumerWidget {
  const AccountButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider);
    if (user == null) return const SizedBox.square(dimension: 48);
    return MapCircleButton(
      tooltip: 'Tài khoản',
      onPressed: () async {
        final logout = await showModalBottomSheet<bool>(
          context: context,
          useSafeArea: true,
          builder: (sheet) => PointerInterceptor(
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: brandTint,
                          child: Text(
                            initials(user.name),
                            style: const TextStyle(
                              color: brandGreen,
                              fontWeight: FontWeight.w700,
                              fontSize: 18,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user.name,
                                style: Theme.of(sheet).textTheme.titleMedium,
                              ),
                              Text(
                                '${user.role.label} · ${user.phone}',
                                style: const TextStyle(color: muted),
                              ),
                              Text(
                                user.email,
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(height: 1),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.logout_rounded, color: danger),
                      title: const Text(
                        'Đăng xuất',
                        style: TextStyle(
                          color: danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: () => Navigator.pop(sheet, true),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        if (logout != true || !context.mounted) return;
        if (await confirm(
          context,
          'Đăng xuất?',
          'Bạn muốn đăng xuất khỏi tài khoản hiện tại?',
        )) {
          await ref.read(sessionProvider.notifier).logout();
        }
      },
      child: Text(
        initials(user.name),
        style: const TextStyle(
          color: brandGreen,
          fontWeight: FontWeight.w700,
          fontSize: 15,
        ),
      ),
    );
  }
}

/// A full-screen map with floating controls and a draggable bottom sheet.
///
/// On wide screens the sheet becomes a side panel. The map is told how much of
/// it is covered (through [MapViewport]) so markers stay in the visible part.
class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    required this.map,
    required this.panel,
    this.footer,
    this.topCenter,
    this.mapOverlay,
    this.sheetSize = .45,
    this.sheetController,
    this.showAccount = true,
  });
  final Widget map, panel;
  final Widget? footer, topCenter, mapOverlay;

  /// Opening height of the sheet, as a share of the space above [footer].
  final double sheetSize;
  final DraggableScrollableController? sheetController;
  final bool showAccount;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _localSheet = DraggableScrollableController();
  DraggableScrollableController get sheetController =>
      widget.sheetController ?? _localSheet;
  Widget? get footer => widget.footer;
  Widget? get topCenter => widget.topCenter;
  Widget? get mapOverlay => widget.mapOverlay;
  Widget get map => widget.map;
  Widget get panel => widget.panel;
  bool get showAccount => widget.showAccount;
  double get sheetSize => widget.sheetSize;
  @override
  void dispose() {
    _localSheet.dispose();
    super.dispose();
  }

  static const _topBarHeight = 64.0;

  Widget _topBar(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (Navigator.of(context).canPop())
            MapCircleButton(
              tooltip: 'Quay lại',
              icon: Icons.arrow_back_rounded,
              onPressed: () => Navigator.of(context).maybePop(),
            )
          else
            const SizedBox.square(dimension: 48),
          Expanded(
            child: Center(
              child: topCenter == null
                  ? null
                  : PointerInterceptor(child: topCenter!),
            ),
          ),
          if (showAccount) ...[
            const NotificationBell(),
            const AccountButton(),
          ] else
            const SizedBox.square(dimension: 48),
        ],
      ),
    ),
  );

  Widget _footer(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: line)),
    ),
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: footer!,
    ),
  );

  Widget _mapLayer(EdgeInsets insets, BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      MapViewport(insets: insets, child: map),
      if (mapOverlay case final overlay?)
        Positioned.fill(
          child: Padding(
            padding: insets,
            child: IgnorePointer(child: overlay),
          ),
        ),
      Positioned(top: 0, left: 0, right: 0, child: _topBar(context)),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: LayoutBuilder(
      builder: (context, c) {
        final top = MediaQuery.paddingOf(context).top + _topBarHeight;
        if (c.maxWidth >= 700) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 420,
                child: Column(
                  children: [
                    Expanded(
                      child: SafeArea(
                        right: false,
                        bottom: footer == null,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                          child: panel,
                        ),
                      ),
                    ),
                    if (footer != null) _footer(context),
                  ],
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: _mapLayer(EdgeInsets.only(top: top), context)),
            ],
          );
        }
        return Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, area) {
                  final size = sheetSize.clamp(.2, .9);
                  final minSize = math.min(size, .22);
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      ListenableBuilder(
                        listenable: sheetController,
                        builder: (context, _) {
                          final fraction = sheetController.isAttached
                              ? sheetController.size
                              : size;
                          return _mapLayer(
                            EdgeInsets.only(
                              top: top,
                              bottom: area.maxHeight * fraction,
                            ),
                            context,
                          );
                        },
                      ),
                      DraggableScrollableSheet(
                        controller: sheetController,
                        initialChildSize: size,
                        minChildSize: minSize,
                        maxChildSize: .94,
                        snap: true,
                        snapSizes: [if (size > minSize && size < .94) size],
                        builder: (context, scroll) => PointerInterceptor(
                          child: Material(
                            color: Colors.white,
                            elevation: 12,
                            shadowColor: Colors.black38,
                            clipBehavior: Clip.antiAlias,
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(radiusSheet),
                              ),
                            ),
                            child: ListView(
                              controller: scroll,
                              padding: EdgeInsets.fromLTRB(
                                20,
                                0,
                                20,
                                24 +
                                    (footer == null
                                        ? MediaQuery.paddingOf(context).bottom
                                        : 0),
                              ),
                              children: [
                                Center(
                                  child: Container(
                                    width: 40,
                                    height: 5,
                                    margin: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: line,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                ),
                                panel,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            if (footer != null) _footer(context),
          ],
        );
      },
    ),
  );
}

/// A small pill that floats over the map, e.g. the driver's status.
class MapStatusChip extends StatelessWidget {
  const MapStatusChip({
    super.key,
    required this.label,
    this.color = brandGreen,
  });
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 3,
    shadowColor: Colors.black26,
    shape: const StadiumBorder(),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Expanding rings around an icon, shown while something is being searched.
class PulseRings extends StatefulWidget {
  const PulseRings({super.key, this.icon = Icons.search_rounded});
  final IconData icon;
  @override
  State<PulseRings> createState() => _PulseRingsState();
}

class _PulseRingsState extends State<PulseRings>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 56,
    child: AnimatedBuilder(
      animation: controller,
      builder: (context, child) => Stack(
        alignment: Alignment.center,
        children: [
          for (final shift in [0.0, .5])
            Builder(
              builder: (_) {
                final t = (controller.value + shift) % 1;
                return Container(
                  width: 24 + 32 * t,
                  height: 24 + 32 * t,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: brandGreen.withValues(alpha: .28 * (1 - t)),
                  ),
                );
              },
            ),
          child!,
        ],
      ),
      child: Container(
        width: 30,
        height: 30,
        decoration: const BoxDecoration(
          color: brandGreen,
          shape: BoxShape.circle,
        ),
        child: Icon(widget.icon, color: Colors.white, size: 18),
      ),
    ),
  );
}

/// A slider the user drags to the end to confirm, so a bump on the road
/// cannot trigger the action. Screen readers can activate it with a tap.
class SwipeToConfirm extends StatefulWidget {
  const SwipeToConfirm({super.key, required this.label, this.onConfirmed});
  final String label;
  final Future<void> Function()? onConfirmed;
  @override
  State<SwipeToConfirm> createState() => _SwipeToConfirmState();
}

class _SwipeToConfirmState extends State<SwipeToConfirm> {
  static const _height = 60.0, _knob = 52.0;
  double offset = 0;
  bool dragging = false, busy = false;

  Future<void> run() async {
    if (busy || widget.onConfirmed == null) return;
    setState(() => busy = true);
    try {
      await widget.onConfirmed!();
    } catch (e) {
      if (mounted) showFailure(context, e);
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          offset = 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final travel = math.max(0.0, c.maxWidth - _knob - 8);
      final enabled = widget.onConfirmed != null && !busy;
      final progress = travel == 0 ? 0.0 : offset / travel;
      return Semantics(
        button: true,
        enabled: enabled,
        label: '${widget.label}. Vuốt sang phải để xác nhận',
        onTap: enabled ? run : null,
        excludeSemantics: true,
        child: Container(
          height: _height,
          decoration: BoxDecoration(
            color: enabled ? brandGreen : muted,
            borderRadius: BorderRadius.circular(_height / 2),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: Center(
                  child: Opacity(
                    opacity: (1 - progress * 1.4).clamp(0, 1),
                    child: Padding(
                      padding: const EdgeInsets.only(left: _knob),
                      child: Text(
                        busy ? 'Đang cập nhật…' : widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedPositioned(
                duration: dragging
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                left: 4 + offset,
                top: 4,
                child: GestureDetector(
                  onHorizontalDragStart: enabled
                      ? (_) => setState(() => dragging = true)
                      : null,
                  onHorizontalDragUpdate: enabled
                      ? (d) => setState(
                          () =>
                              offset = (offset + d.delta.dx).clamp(0.0, travel),
                        )
                      : null,
                  onHorizontalDragEnd: enabled
                      ? (_) {
                          final done = offset >= travel * .85;
                          setState(() {
                            dragging = false;
                            offset = done ? travel : 0;
                          });
                          if (done) run();
                        }
                      : null,
                  child: Container(
                    width: _knob,
                    height: _knob,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: busy
                        ? const Padding(
                            padding: EdgeInsets.all(15),
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        : Icon(
                            Icons.double_arrow_rounded,
                            color: enabled ? brandGreen : muted,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
