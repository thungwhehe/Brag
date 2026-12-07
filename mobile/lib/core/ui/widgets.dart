import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../app/providers.dart';
import '../models.dart';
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

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.route_rounded, color: brandGreen, size: 28),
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
        actions: logout && ref.watch(sessionProvider) != null
            ? [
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
              ]
            : null,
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

class Surface extends StatelessWidget {
  const Surface({super.key, required this.child, this.padding = 16});
  final Widget child;
  final double padding;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: line),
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
  });
  final String label;
  final Future<void> Function()? onPressed;
  final bool secondary, destructive;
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
        : Text(widget.label, textAlign: TextAlign.center);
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
  Widget build(BuildContext context) => Column(
    children: [
      _point(
        Icons.radio_button_checked,
        'Điểm đón',
        from.meetingLabel,
        brandGreen,
      ),
      const SizedBox(height: 16),
      _point(Icons.location_on, 'Điểm đến', to.meetingLabel, ink),
    ],
  );
  Widget _point(IconData icon, String title, String label, Color color) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, color: color, size: 22),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 12, color: muted)),
            Text(
              label,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    ],
  );
}

class FareCard extends StatelessWidget {
  const FareCard(this.estimate, {super.key, this.showDistance = true});
  final FareEstimate estimate;
  final bool showDistance;
  @override
  Widget build(BuildContext context) => Surface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Cước ước tính · ${estimate.vehicleType.label}',
          style: const TextStyle(color: muted),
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
          const SizedBox(height: 8),
          Text(
            'Khoảng cách ước tính: ${estimate.km.toStringAsFixed(1).replaceAll('.', ',')} km',
          ),
          const SizedBox(height: 8),
          const Text(
            'Khoảng cách tính theo tọa độ, không phải lộ trình đường bộ.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ],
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
    child: Material(
      color: selected ? const Color(0xFFF0F7F4) : canvas,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: selected ? brandGreen : line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, size: 20, color: selected ? brandGreen : muted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(fontSize: 12, color: muted),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      place.meetingLabel,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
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
      RideStatus.arrived => 1,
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
                    minHeight: 4,
                    color: brandGreen,
                    backgroundColor: line,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    ['Đến đón', 'Đang đi', 'Hoàn thành'][i],
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11, color: muted),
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
