import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../data/brag_repository.dart'
    show NotificationSource, RideHistorySource;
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
          const Radius.circular(24),
        ),
        Paint()..color = brandGreen,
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

class Brand extends StatelessWidget {
  const Brand({super.key, this.size = 28});
  final double size;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      BrandMark(size: size + 4),
      SizedBox(width: size * .3),
      Text(
        'brag',
        style: TextStyle(
          color: ink,
          fontSize: size,
          height: 1,
          fontWeight: FontWeight.w700,
          letterSpacing: -size * .04,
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
        title: title.isEmpty ? const Brand(size: 22) : Text(title),
        actionsPadding: const EdgeInsets.only(right: 4),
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
          : DecoratedBox(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: line)),
              ),
              child: SafeArea(child: bottom!),
            ),
    );
  }
}

/// A small heading over a group of rows, e.g. "Hành khách và điểm đón".
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.titleMedium),
        ),
        ?trailing,
      ],
    ),
  );
}

/// A neutral round avatar. People have no photo here, so a silhouette reads
/// better than two initials in a tinted circle.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    this.size = 40,
    this.icon,
    this.background = softFill,
  });
  final double size;
  final IconData? icon;
  final Color background;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: background, shape: BoxShape.circle),
    child: Icon(
      icon ?? Icons.person_outline_rounded,
      size: size * .52,
      color: muted,
    ),
  );
}

/// A Vietnamese number plate, drawn like the real one so a rider can match it
/// to the car at the kerb.
class LicensePlate extends StatelessWidget {
  const LicensePlate(this.plate, {super.key, this.large = false});
  final String plate;
  final bool large;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Biển số $plate',
    excludeSemantics: true,
    child: Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? 8 : 6,
        vertical: large ? 3 : 1,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: ink, width: large ? 1.6 : 1.3),
        borderRadius: BorderRadius.circular(large ? 5 : 4),
      ),
      child: Text(
        plate,
        maxLines: 1,
        style: TextStyle(
          fontSize: large ? 16 : 12,
          height: 1.3,
          fontWeight: FontWeight.w700,
          letterSpacing: large ? .6 : .3,
          color: ink,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ),
  );
}

/// Seats as small blocks: filled ones are still free.
class SeatMeter extends StatelessWidget {
  const SeatMeter({super.key, required this.free, required this.total});
  final int free, total;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < total.clamp(0, 8); i++)
        Container(
          width: 7,
          height: 10,
          margin: const EdgeInsets.only(right: 3),
          decoration: BoxDecoration(
            color: i < free ? brandGreen : line,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
    ],
  );
}

/// A quiet message inside a page, e.g. a connection or GPS problem.
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.error = false,
    this.action,
  });
  final String message;
  final IconData icon;
  final bool error;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
    decoration: BoxDecoration(
      color: error ? const Color(0xFFFDF1EF) : softFill,
      borderRadius: BorderRadius.circular(radiusControl),
    ),
    child: Row(
      children: [
        Icon(icon, size: 20, color: error ? danger : muted),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            message,
            style: TextStyle(color: error ? danger : ink, fontSize: 13),
          ),
        ),
        ?action,
        if (action == null) const SizedBox(width: 8),
      ],
    ),
  );
}

/// A grouped block of content: white with a hairline border. [soft] fills it
/// grey instead, for a quiet aside inside a sheet.
class Surface extends StatelessWidget {
  const Surface({
    super.key,
    required this.child,
    this.padding = 16,
    this.soft = false,
  });
  final Widget child;
  final double padding;
  final bool soft;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(
      color: soft ? softFill : Colors.white,
      borderRadius: BorderRadius.circular(radiusCard),
      border: soft ? null : Border.all(color: line),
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
                  ? OutlinedButton.styleFrom(foregroundColor: danger)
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
        ? caution
        : brandGreen;
    // A dot and a word: state reads at a glance without a coloured pill.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              color: neutral ? muted : color,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Pickup and drop-off joined by a line, the way a ride is drawn on the map.
class RouteSummary extends StatelessWidget {
  const RouteSummary({
    super.key,
    required this.from,
    required this.to,
    this.fromTime,
    this.toTime,
  });
  final Place from, to;

  /// Optional times in a column to the left, e.g. departure and arrival.
  final String? fromTime, toTime;
  @override
  Widget build(BuildContext context) {
    final times = fromTime != null || toTime != null;
    Widget time(String? text, {bool estimate = false}) => SizedBox(
      width: 52,
      child: Text(
        text ?? '',
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: estimate ? muted : ink,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (times)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [time(fromTime), time(toTime, estimate: true)],
            ),
          const Padding(
            padding: EdgeInsets.only(top: 5, bottom: 5),
            child: SizedBox(
              width: 12,
              child: Column(
                children: [
                  RouteDot(),
                  Expanded(
                    child: VerticalDivider(
                      width: 12,
                      thickness: 1.5,
                      color: Color(0xFFC4C8CF),
                    ),
                  ),
                  RouteDot(destination: true),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _point('Điểm đón', from),
                const SizedBox(height: 14),
                _point('Điểm đến', to),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _point(String role, Place place) => Semantics(
    label: '$role: ${place.meetingLabel}',
    excludeSemantics: true,
    child: Text(
      place.shortMeetingLabel,
      style: const TextStyle(
        fontSize: 15,
        height: 1.35,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// The pickup dot (accent circle) or drop-off marker (ink square).
class RouteDot extends StatelessWidget {
  const RouteDot({super.key, this.destination = false, this.size = 11});
  final bool destination;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: destination ? ink : brandGreen,
      shape: destination ? BoxShape.rectangle : BoxShape.circle,
      borderRadius: destination ? BorderRadius.circular(2) : null,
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
    padding: 14,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cước ước tính · ${estimate.vehicleType.label}',
                    style: const TextStyle(color: muted, fontSize: 13),
                  ),
                  if (showDistance)
                    Text(
                      'Quãng đường khoảng ${km(estimate.km)}',
                      style: const TextStyle(color: muted, fontSize: 13),
                    ),
                  if (estimate.surged)
                    Text(
                      'Đã gồm giá cao điểm ${multiplier(estimate.surge)}',
                      style: const TextStyle(color: caution, fontSize: 13),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              money(estimate.fare),
              style: const TextStyle(
                color: ink,
                fontSize: 22,
                letterSpacing: -.5,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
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
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 28, color: const Color(0xFF9A9FA8)),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted, fontSize: 13),
        ),
        if (action != null) ...[const SizedBox(height: 20), action!],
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
    this.flat = false,
  });
  final String label;
  final Place place;
  final bool selected;

  /// [Icons.radio_button_checked] marks the pickup; anything else the
  /// destination. Both are drawn as the map's route markers.
  final IconData icon;
  final VoidCallback onPressed;

  /// Drops the border, for rows stacked inside a [RouteBox].
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final pickup = icon == Icons.radio_button_checked;
    final row = InkWell(
      onTap: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
          child: Row(
            children: [
              SizedBox(
                width: 14,
                child: Center(child: RouteDot(destination: !pickup)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(fontSize: 12, color: muted),
                    ),
                    Text(
                      place.shortMeetingLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        // Flat rows let the RouteBox connector show through.
        color: selected
            ? brandTint
            : flat
            ? Colors.transparent
            : Colors.white,
        shape: flat
            ? null
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radiusControl),
                side: BorderSide(
                  color: selected ? brandGreen : line,
                  width: selected ? 1.5 : 1,
                ),
              ),
        clipBehavior: flat ? Clip.none : Clip.antiAlias,
        child: row,
      ),
    );
  }
}

/// Pickup over destination in one bordered box, joined by a dashed line, with
/// an optional action (such as swapping the two) on the right.
class RouteBox extends StatelessWidget {
  const RouteBox({
    super.key,
    required this.pickup,
    required this.destination,
    this.trailing,
  });
  final Widget pickup, destination;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(radiusCard),
    ),
    clipBehavior: Clip.antiAlias,
    child: Row(
      children: [
        Expanded(
          child: Stack(
            children: [
              // The connector between the two markers.
              const Positioned(
                left: 20.25,
                top: 34,
                bottom: 34,
                child: SizedBox(
                  width: 1.5,
                  child: ColoredBox(color: Color(0xFFC4C8CF)),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  pickup,
                  const Divider(indent: 42, height: 1),
                  destination,
                ],
              ),
            ],
          ),
        ),
        if (trailing case final action?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: action,
          ),
      ],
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: List.generate(
          3,
          (i) => Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: i == 0 ? 0 : 2, right: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i < index ? brandGreen : line,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      status == RideStatus.arrived ? 'Đã đến' : 'Đến đón',
                      'Đang đi',
                      'Hoàn thành',
                    ][i],
                    style: TextStyle(
                      fontSize: 12,
                      color: i == index - 1 ? ink : muted,
                      fontWeight: i == index - 1
                          ? FontWeight.w600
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
            icon: const Icon(Icons.groups_outlined, size: 20),
            style: TextButton.styleFrom(
              foregroundColor: muted,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              shape: const RoundedRectangleBorder(),
              textStyle: const TextStyle(
                fontFamily: 'BeVietnamPro',
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            label: Text(title, textAlign: TextAlign.center),
          ),
        )
      : ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(radiusControl),
            ),
            child: const Icon(Icons.groups_outlined, color: ink, size: 22),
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
    final history =
        user.role == AppRole.passenger &&
        ref.watch(repositoryProvider) is RideHistorySource;
    return MapCircleButton(
      tooltip: 'Tài khoản',
      onPressed: () async {
        final action = await showModalBottomSheet<String>(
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
                        const PersonAvatar(size: 52),
                        const SizedBox(width: 14),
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
                    if (history) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.history_rounded, color: ink),
                        title: const Text(
                          'Chuyến đi của tôi',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: muted,
                        ),
                        onTap: () => Navigator.pop(sheet, 'history'),
                      ),
                      const Divider(height: 1),
                    ],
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
                      onTap: () => Navigator.pop(sheet, 'logout'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        if (!context.mounted) return;
        if (action == 'history') {
          context.go('/passenger/history');
          return;
        }
        if (action != 'logout') return;
        if (await confirm(
          context,
          'Đăng xuất?',
          'Bạn muốn đăng xuất khỏi tài khoản hiện tại?',
        )) {
          await ref.read(sessionProvider.notifier).logout();
        }
      },
      icon: Icons.person_outline_rounded,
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
                                    width: 36,
                                    height: 4,
                                    margin: const EdgeInsets.only(
                                      top: 8,
                                      bottom: 14,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFD5D8DD),
                                      borderRadius: BorderRadius.circular(2),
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
