import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../data/traffic_service.dart';
import 'theme.dart';
import 'traffic_controller.dart';

Color trafficColor(TrafficLevel level) =>
    Color(int.parse(level.hex.substring(1), radix: 16) | 0xff000000);
String _time(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

class TrafficControls extends StatelessWidget {
  const TrafficControls(
    this.traffic, {
    super.key,
    required this.insets,
    required this.navigating,
  });
  final TrafficController traffic;
  final EdgeInsets insets;
  final bool navigating;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final bottom = insets.bottom + (navigating ? 105 : 38);
      if (size.maxHeight - bottom - insets.top < 50 || size.maxWidth < 120) {
        return const SizedBox.shrink();
      }
      return Stack(
        children: [
          Positioned(
            left: 12,
            right: navigating ? 16 : 68,
            bottom: bottom,
            child: ListenableBuilder(
              listenable: traffic,
              builder: (context, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PointerInterceptor(
                    child: Material(
                      color: traffic.enabled ? brandGreen : Colors.white,
                      shape: const CircleBorder(),
                      elevation: 3,
                      child: IconButton(
                        tooltip: traffic.enabled
                            ? 'Tắt giao thông'
                            : 'Bật giao thông',
                        onPressed: traffic.toggle,
                        icon: Icon(
                          Icons.traffic_outlined,
                          color: traffic.enabled ? Colors.white : brandGreen,
                        ),
                        style: IconButton.styleFrom(
                          minimumSize: const Size.square(44),
                        ),
                      ),
                    ),
                  ),
                  if (traffic.enabled) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: PointerInterceptor(
                        child: Material(
                          color: Colors.white,
                          elevation: 3,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _legend(context, traffic),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 234),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        for (final level in TrafficLevel.values)
                                          Expanded(
                                            child: Container(
                                              height: 6,
                                              margin: const EdgeInsets.only(
                                                right: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: trafficColor(level),
                                                borderRadius:
                                                    BorderRadius.circular(3),
                                              ),
                                            ),
                                          ),
                                        const SizedBox(width: 4),
                                        const Text(
                                          '© HERE',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      traffic.loading
                                          ? 'Đang tải giao thông…'
                                          : traffic.message ??
                                                (traffic.updated == null
                                                    ? 'Chờ lần cập nhật tiếp theo'
                                                    : 'Cập nhật ${_time(traffic.updated!)}  ·  Chú giải'),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

Future<void> _legend(
  BuildContext context,
  TrafficController controller,
) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (context) => PointerInterceptor(
    child: SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .77,
        ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
          shrinkWrap: true,
          children: [
            Text(
              'Tình hình giao thông',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              '© HERE${controller.updated == null ? '' : '  ·  Cập nhật ${_time(controller.updated!)}'}',
              style: const TextStyle(color: muted),
            ),
            if (controller.autoRefresh && controller.interval.inSeconds >= 60)
              Text(
                controller.interval.inSeconds % 60 == 0
                    ? 'Tự cập nhật mỗi ${controller.interval.inMinutes} phút'
                    : 'Tự cập nhật mỗi ${controller.interval.inSeconds} giây',
                style: const TextStyle(color: muted),
              ),
            if (controller.sourceUpdated case final time?)
              Text(
                'Dữ liệu lúc ${_time(time)} ngày ${time.day}/${time.month}',
                style: const TextStyle(color: muted),
              ),
            if (controller.message case final message?)
              Text(message, style: const TextStyle(color: muted)),
            const SizedBox(height: 14),
            for (final level in TrafficLevel.values)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 7,
                      decoration: BoxDecoration(
                        color: trafficColor(level),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Text(level.label),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            const Text(
              'Chỉ tuyến đang đi được tô màu. Chạm vào từng đoạn để xem tốc độ. Đoạn màu xám chưa có dữ liệu.',
              style: TextStyle(color: muted),
            ),
          ],
        ),
      ),
    ),
  ),
);

String _speed(Object? value) => value is num && value.isFinite && value >= 0
    ? '${value.round()} km/h'
    : 'Chưa có dữ liệu';

Future<void> showTrafficSegment(BuildContext context, TrafficJson props) {
  final level =
      TrafficLevel.values
          .where((level) => level.hex == props['trafficColor'])
          .firstOrNull ??
      TrafficLevel.from(props);
  final name = props['description']?.toString().trim() ?? '';
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    builder: (context) => PointerInterceptor(
      child: SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
          children: [
            Text(
              name.isEmpty ? 'Đường chưa có tên' : name,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.circle, size: 14, color: trafficColor(level)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    level.label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const Divider(height: 28),
            for (final item in [
              ('Tốc độ hiện tại', props['speedKmh']),
              ('Khi đường thoáng', props['freeFlowKmh']),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Expanded(child: Text(item.$1)),
                    Flexible(
                      child: Text(
                        _speed(item.$2),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            const Text('© HERE', style: TextStyle(fontSize: 12, color: muted)),
          ],
        ),
      ),
    ),
  );
}
