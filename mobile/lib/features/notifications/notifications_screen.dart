import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/data/brag_repository.dart';
import '../../core/models.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

/// "5 phút trước" for recent notifications, the date for older ones.
String timeAgo(DateTime at, DateTime now) {
  final age = now.difference(at);
  if (age < const Duration(minutes: 1)) return 'Vừa xong';
  if (age < const Duration(hours: 1)) return '${age.inMinutes} phút trước';
  if (age < const Duration(days: 1)) return '${age.inHours} giờ trước';
  return dateLabel(at.toLocal());
}

IconData _icon(AppNotification n) => switch (n.type) {
  'DRIVER_APPROVED' => Icons.verified_outlined,
  'ACCOUNT_LOCKED' => Icons.lock_outline_rounded,
  'RIDE_CANCELLED' || 'RIDE_NO_DRIVER' => Icons.cancel_outlined,
  'RIDE_COMPLETED' => Icons.flag_outlined,
  _ when n.carpool => Icons.groups_outlined,
  _ => Icons.local_taxi_outlined,
};

/// The notification centre (FR-30): newest first, unread ones highlighted.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key, this.clock = DateTime.now});
  final DateTime Function() clock;
  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool loading = true, loadingMore = false;
  Object? error;

  NotificationSource get source =>
      ref.read(repositoryProvider) as NotificationSource;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => error = null);
    try {
      await source.loadNotifications();
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> loadMore() async {
    setState(() => loadingMore = true);
    try {
      await source.loadNotifications(more: true);
    } catch (e) {
      if (mounted) showFailure(context, e);
    } finally {
      if (mounted) setState(() => loadingMore = false);
    }
  }

  Future<void> open(AppNotification n) async {
    final repo = ref.read(repositoryProvider);
    if (!n.read) {
      try {
        await source.markNotificationRead(n.id);
      } catch (e) {
        if (mounted) showFailure(context, e);
        return;
      }
    }
    if (!mounted) return;
    // Only a ride still in progress has a screen to go back to.
    final ride = repo.rides
        .where((r) => r.id == n.rideId && !r.status.terminal)
        .firstOrNull;
    if (ride == null) return;
    context.go(
      repo.currentUser?.role == AppRole.passenger
          ? '/passenger/ride/${ride.id}'
          : '/driver',
    );
  }

  @override
  Widget build(BuildContext context) {
    final source = switch (ref.watch(dataProvider).repo) {
      final NotificationSource source => source,
      _ => null,
    };
    if (source == null) {
      return const BragPage(
        title: 'Thông báo',
        child: EmptyState(
          'Chưa hỗ trợ thông báo',
          'Chế độ xem thử này không có thông báo.',
          icon: Icons.notifications_off_outlined,
        ),
      );
    }
    final items = source.notifications, unread = source.unreadCount;
    final now = widget.clock();
    return BragPage(
      title: 'Thông báo',
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: RefreshIndicator(
            onRefresh: load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                if (unread > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$unread thông báo chưa đọc',
                            style: const TextStyle(color: muted),
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            try {
                              await source.markAllNotificationsRead();
                            } catch (e) {
                              if (context.mounted) showFailure(context, e);
                            }
                          },
                          child: const Text('Đánh dấu đã đọc tất cả'),
                        ),
                      ],
                    ),
                  ),
                if (items.isEmpty && loading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (items.isEmpty && error != null)
                  EmptyState(
                    'Không tải được thông báo',
                    error is AppFailure
                        ? (error as AppFailure).message
                        : 'Vui lòng thử lại.',
                    icon: Icons.cloud_off_rounded,
                    action: ActionButton(label: 'Thử lại', onPressed: load),
                  )
                else if (items.isEmpty)
                  const EmptyState(
                    'Chưa có thông báo',
                    'Thông báo về chuyến đi và tài khoản sẽ xuất hiện tại đây.',
                    icon: Icons.notifications_none_rounded,
                  ),
                for (final n in items) ...[
                  _NotificationTile(n, now: now, onTap: () => open(n)),
                  const Divider(indent: 72),
                ],
                if (source.hasMoreNotifications)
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

class _NotificationTile extends StatelessWidget {
  const _NotificationTile(this.n, {required this.now, required this.onTap});
  final AppNotification n;
  final DateTime now;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    label: n.read ? null : 'Chưa đọc',
    child: Material(
      color: n.read ? Colors.transparent : brandTint,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: n.read ? softFill : Colors.white,
                  borderRadius: BorderRadius.circular(radiusControl),
                ),
                child: Icon(_icon(n), size: 20, color: n.read ? muted : ink),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n.title,
                      style: TextStyle(
                        fontWeight: n.read ? FontWeight.w500 : FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(n.body, style: TextStyle(color: n.read ? muted : ink)),
                    const SizedBox(height: 4),
                    Text(
                      timeAgo(n.createdAt, now),
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (!n.read)
                const Padding(
                  padding: EdgeInsets.only(left: 8, top: 6),
                  child: CircleAvatar(radius: 4, backgroundColor: brandGreen),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
