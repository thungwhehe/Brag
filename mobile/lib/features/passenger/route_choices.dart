import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../core/data/goong_service.dart';
import '../../core/data/route_traffic.dart';
import '../../core/data/traffic_service.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/traffic_controller.dart';
import '../../core/ui/traffic_controls.dart';
import '../../core/ui/widgets.dart';

String _distance(double meters) {
  if (meters < 10) return '< 10 m';
  final rounded = (meters / 10).round() * 10;
  return rounded < 1000 ? '$rounded m' : km(rounded / 1000);
}

String _title(int index, GoongRoute route) =>
    'Tuyến ${index + 1}${route.durationSeconds > 0 ? ' · ${(route.durationSeconds / 60).ceil()} phút' : ''}';

String _status(RouteTraffic data) {
  final level = data.worst;
  if (level == TrafficLevel.unknown) return 'Chưa có dữ liệu';
  if (level == TrafficLevel.clear && data.unknown == 0) return level.label;
  final distance = _distance(data.distanceAt(level));
  return '${level.label} · $distance';
}

class RouteChoices extends StatelessWidget {
  const RouteChoices({
    required this.selected,
    required this.alternatives,
    required this.traffic,
    required this.onSelected,
    super.key,
  });

  final GoongRoute selected;
  final List<GoongRoute> alternatives;
  final TrafficController traffic;
  final ValueChanged<GoongRoute> onSelected;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: traffic,
    builder: (context, _) {
      final flow = traffic.flow;
      final multiple = alternatives.length > 1;
      if (!traffic.enabled || flow == null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (multiple)
              Wrap(
                spacing: 8,
                children: [
                  for (final (i, route) in alternatives.indexed)
                    ChoiceChip(
                      selected: route == selected,
                      showCheckmark: false,
                      label: Text(_title(i, route)),
                      onSelected: (_) => onSelected(route),
                    ),
                ],
              ),
            if (traffic.enabled)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  traffic.loading
                      ? 'Đang cập nhật giao thông…'
                      : traffic.message ?? 'Chờ dữ liệu giao thông…',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        );
      }
      final routes = multiple ? alternatives : [selected];
      final time = traffic.sourceUpdated ?? traffic.updated!;
      final clock = MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay.fromDateTime(time),
        alwaysUse24HourFormat: true,
      );
      final stamp = DateUtils.isSameDay(time, DateTime.now())
          ? clock
          : '$clock · ${time.day}/${time.month}';
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            for (final (i, route) in routes.indexed)
              _TrafficOption(
                title: multiple ? _title(i, route) : 'Giao thông',
                data: flow.summarize(route),
                selected: multiple && route == selected,
                onSelect: route == selected ? null : () => onSelected(route),
                stamp: stamp,
              ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 6,
              children: [
                Text('© HERE · $stamp', style: _caption),
                const Text(
                  'Đoạn xám viền đậm chưa có dữ liệu',
                  style: _caption,
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

const _caption = TextStyle(fontSize: 11, color: muted);

class _TrafficOption extends StatelessWidget {
  const _TrafficOption({
    required this.title,
    required this.data,
    required this.selected,
    required this.onSelect,
    required this.stamp,
  });
  final String title, stamp;
  final RouteTraffic data;
  final bool selected;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    void details() => _showDetails(context, title, data, stamp);
    return Material(
      color: selected ? brandTint : canvas,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: selected ? brandGreen : line),
        borderRadius: BorderRadius.circular(radiusControl),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              selected: selected,
              button: true,
              hint: 'Có dữ liệu trên ${data.coverage}% tuyến',
              child: InkWell(
                onTap: onSelect ?? details,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      runAlignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: selected ? brandGreen : ink,
                          ),
                        ),
                        _LevelLabel(data.worst, _status(data)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Chi tiết giao thông · $title',
            onPressed: details,
            icon: const Icon(
              Icons.chevron_right_rounded,
              color: muted,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

class _LevelLabel extends StatelessWidget {
  const _LevelLabel(this.level, this.text);
  final TrafficLevel level;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 9, color: trafficColor(level)),
      const SizedBox(width: 5),
      Flexible(
        child: Text(
          text,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    ],
  );
}

Future<void> _showDetails(
  BuildContext context,
  String title,
  RouteTraffic data,
  String stamp,
) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (context) => PointerInterceptor(
    child: SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .75,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            Text(
              '© HERE · $stamp · Có dữ liệu trên ${data.coverage}% tuyến',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            const Text(
              'Các đoạn theo chiều đi',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            for (final part in data.stretches) ...[
              const Divider(height: 20),
              if (part.street != null) Text(part.street!),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                children: [
                  _LevelLabel(
                    part.level,
                    part.level == TrafficLevel.unknown
                        ? 'Chưa có dữ liệu'
                        : part.level.label,
                  ),
                  Text(
                    [
                      _distance(part.meters),
                      if (part.speedKmh case final speed?)
                        '${speed.round()} km/h',
                    ].join(' · '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Các đoạn được ước tính theo vị trí và chiều đi trong vùng bản đồ đang xem. Nhãn tuyến cho biết mức ùn tắc cao nhất và tổng chiều dài ở mức đó. Dữ liệu HERE chưa được dùng để tính giờ đến hay giá cước.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    ),
  ),
);
