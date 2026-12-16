import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/data/brag_repository.dart';
import '../../core/models.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

/// FR-03: the passenger's rides, newest first, a page at a time.
class RideHistoryScreen extends ConsumerStatefulWidget {
  const RideHistoryScreen({super.key});
  @override
  ConsumerState<RideHistoryScreen> createState() => _RideHistoryScreenState();
}

class _RideHistoryScreenState extends ConsumerState<RideHistoryScreen> {
  final rides = <Ride>[];
  int page = 0;
  bool loading = true, loadingMore = false, hasMore = false;
  Object? error;

  /// Bumped on every reload, so a page that arrives late is dropped.
  int version = 0;

  RideHistorySource? get source => switch (ref.read(repositoryProvider)) {
    final RideHistorySource source => source,
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final source = this.source;
    if (source == null) return;
    final current = ++version;
    setState(() => error = null);
    try {
      final first = await source.rideHistory();
      if (!mounted || current != version) return;
      setState(() {
        rides
          ..clear()
          ..addAll(first.rides);
        page = 0;
        hasMore = first.hasMore;
      });
    } catch (e) {
      if (mounted && current == version) setState(() => error = e);
    } finally {
      if (mounted && current == version) setState(() => loading = false);
    }
  }

  Future<void> loadMore() async {
    final source = this.source;
    if (source == null || loadingMore) return;
    final current = version;
    setState(() => loadingMore = true);
    try {
      final next = await source.rideHistory(page: page + 1);
      if (!mounted || current != version) return;
      setState(() {
        // A ride booked meanwhile shifts the pages by one: skip repeats.
        final known = {for (final r in rides) r.id};
        rides.addAll(next.rides.where((r) => !known.contains(r.id)));
        page++;
        hasMore = next.hasMore;
      });
    } catch (e) {
      if (mounted) showFailure(context, e);
    } finally {
      if (mounted) setState(() => loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(dataProvider).repo;
    if (repo is! RideHistorySource) {
      return const BragPage(
        title: 'Chuyến đi của tôi',
        child: EmptyState(
          'Chưa hỗ trợ lịch sử chuyến',
          'Chế độ xem thử này không lưu chuyến đi.',
          icon: Icons.history_toggle_off_rounded,
        ),
      );
    }
    return BragPage(
      title: 'Chuyến đi của tôi',
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: RefreshIndicator(
            onRefresh: load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                if (rides.isEmpty && loading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (rides.isEmpty && error != null)
                  EmptyState(
                    'Không tải được chuyến đi',
                    error is AppFailure
                        ? (error as AppFailure).message
                        : 'Vui lòng thử lại.',
                    icon: Icons.cloud_off_rounded,
                    action: ActionButton(label: 'Thử lại', onPressed: load),
                  )
                else if (rides.isEmpty)
                  const EmptyState(
                    'Chưa có chuyến đi',
                    'Các chuyến bạn đặt sẽ xuất hiện tại đây.',
                    icon: Icons.history_rounded,
                  ),
                for (final ride in rides) ...[
                  _RideTile(
                    ride,
                    driver: ride.driverId == null
                        ? null
                        : repo.account(ride.driverId!),
                    // Only a ride still going has a screen to open.
                    onTap: ride.status.terminal
                        ? null
                        : () => context.go('/passenger/ride/${ride.id}'),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                ],
                if (hasMore)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: loadingMore
                          ? const CircularProgressIndicator()
                          : OutlinedButton(
                              onPressed: loadMore,
                              child: const Text('Xem thêm'),
                            ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RideTile extends StatelessWidget {
  const _RideTile(this.ride, {required this.driver, required this.onTap});
  final Ride ride;
  final Account? driver;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final status = ride.status;
    final details = [
      ride.estimate.vehicleType.label,
      if (driver case final d? when d.name.isNotEmpty) d.name,
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    dateLabel(ride.createdAt.toLocal()),
                    style: const TextStyle(color: muted, fontSize: 13),
                  ),
                ),
                StatusBadge(
                  status.label,
                  error: status == RideStatus.cancelled,
                  warning: !status.terminal,
                ),
              ],
            ),
            const SizedBox(height: 10),
            RouteSummary(from: ride.pickup, to: ride.destination),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        details,
                        style: const TextStyle(color: muted, fontSize: 13),
                      ),
                      if (ride.estimate.surged)
                        Text(
                          'Gồm giá cao điểm ${multiplier(ride.estimate.surge)}',
                          style: const TextStyle(color: caution, fontSize: 13),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  money(ride.estimate.fare),
                  style: const TextStyle(
                    color: ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
