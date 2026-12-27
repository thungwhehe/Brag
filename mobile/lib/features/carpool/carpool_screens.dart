import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/models.dart';
import '../../core/ui/place_search.dart';
import '../../core/ui/ride_map.dart';
import '../../core/ui/widgets.dart';
import '../../core/ui/theme.dart';
import 'carpool_cards.dart';
import 'carpool_route.dart';
import 'carpool_repository.dart';

String _message(Object error) => error is AppFailure
    ? error.message
    : 'Không thể tải dữ liệu. Vui lòng thử lại.';

class CarpoolHome extends ConsumerStatefulWidget {
  const CarpoolHome({super.key});
  @override
  ConsumerState<CarpoolHome> createState() => _CarpoolHomeState();
}

class _CarpoolHomeState extends ConsumerState<CarpoolHome> {
  final email = TextEditingController(), password = TextEditingController();
  final from = TextEditingController(), to = TextEditingController();
  final loginForm = GlobalKey<FormState>();
  bool restoring = true, loading = false, mine = false, hasNext = false;
  int page = 0, version = 0;
  String? error;
  List<Object> rows = [];
  CarpoolRepository get repo => ref.read(carpoolRepositoryProvider);

  @override
  void initState() {
    super.initState();
    Future.microtask(restore);
  }

  Future<void> restore() async {
    if (!mounted) return;
    setState(() {
      restoring = true;
      error = null;
    });
    try {
      await repo.restore();
    } catch (e) {
      if (mounted) setState(() => error = _message(e));
    }
    if (!mounted) return;
    setState(() => restoring = false);
    if (repo.user != null) await load();
  }

  Future<void> load({int targetPage = 0}) async {
    if (!mounted) return;
    final request = ++version;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final driver = repo.user?.role == AppRole.driver;
      if (mine && !driver) {
        final result = await repo.myBookings(page: targetPage);
        if (!mounted || request != version) return;
        setState(() {
          rows = result.items;
          page = result.page;
          hasNext = result.hasNext;
        });
      } else {
        final result = await repo.trips(
          page: targetPage,
          from: from.text,
          to: to.text,
          mine: driver,
        );
        if (!mounted || request != version) return;
        setState(() {
          rows = result.items;
          page = result.page;
          hasNext = result.hasNext;
        });
      }
    } catch (e) {
      if (mounted && request == version) {
        setState(() {
          error = _message(e);
          rows = [];
        });
      }
    } finally {
      if (mounted && request == version) setState(() => loading = false);
    }
  }

  Future<void> openTrip(int id, [CarpoolBooking? booking]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CarpoolDetail(id: id, booking: booking),
      ),
    );
    if (mounted && repo.user != null) await load(targetPage: page);
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    from.dispose();
    to.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(carpoolChangesProvider);
    final user = ref.watch(carpoolRepositoryProvider).user;
    return BragPage(
      title: 'Xe ghép',
      logout: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: restoring
              ? const Center(child: CircularProgressIndicator())
              : user == null
              ? _signIn(context)
              : _signedIn(context, user),
        ),
      ),
    );
  }

  Widget _signIn(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
    children: [
      Text(
        'Tài khoản xe ghép',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 6),
      const Text(
        'Dùng tài khoản xe ghép để tìm chuyến hoặc đăng lịch đi.',
        style: TextStyle(color: muted, fontSize: 15),
      ),
      const SizedBox(height: 24),
      if (error != null) ...[
        Notice(
          message: error!,
          icon: Icons.cloud_off_rounded,
          error: true,
          action: TextButton(
            onPressed: restore,
            child: const Text('Thử kết nối lại'),
          ),
        ),
        const SizedBox(height: 16),
      ],
      Form(
        key: loginForm,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: email,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
              validator: (v) =>
                  v == null || !v.contains('@') ? 'Nhập email hợp lệ' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Mật khẩu'),
              validator: (v) => v == null || v.isEmpty ? 'Nhập mật khẩu' : null,
            ),
            const SizedBox(height: 24),
            ActionButton(
              label: 'Đăng nhập xe ghép',
              onPressed: () async {
                if (!loginForm.currentState!.validate()) return;
                await repo.login(email.text, password.text);
                password.clear();
                if (!mounted) return;
                setState(() {
                  mine = false;
                  rows = [];
                });
                await load();
              },
            ),
          ],
        ),
      ),
    ],
  );

  Widget _tabs() => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: line)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 24,
        children: [
          for (final (value, label) in [
            (false, 'Tìm chuyến'),
            (true, 'Chỗ đã đặt'),
          ])
            Flexible(
              child: _Tab(
                label: label,
                selected: mine == value,
                onTap: loading || mine == value
                    ? null
                    : () {
                        setState(() => mine = value);
                        load();
                      },
              ),
            ),
        ],
      ),
    ),
  );

  Widget _searchBox() {
    Widget field(
      TextEditingController controller,
      String label, {
      bool destination = false,
    }) => Padding(
      padding: const EdgeInsets.only(left: 14),
      child: Row(
        children: [
          SizedBox(
            width: 14,
            child: Center(child: RouteDot(destination: destination)),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: controller,
              textInputAction: destination
                  ? TextInputAction.search
                  : TextInputAction.next,
              onSubmitted: destination && !loading ? (_) => load() : null,
              decoration: InputDecoration(
                labelText: label,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 14,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return RouteBox(
      pickup: field(from, 'Điểm đi'),
      destination: field(to, 'Điểm đến', destination: true),
    );
  }

  Widget _signedIn(BuildContext context, Account user) {
    final driver = user.role == AppRole.driver;
    final passenger = user.role == AppRole.passenger;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${user.name} · ${user.role.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: muted, fontSize: 13),
                ),
              ),
              TextButton(
                onPressed: () async {
                  ++version;
                  await repo.logout();
                  if (mounted) {
                    setState(() {
                      rows = [];
                      error = null;
                    });
                  }
                },
                child: const Text('Đăng xuất'),
              ),
            ],
          ),
        ),
        if (passenger) _tabs(),
        if (driver)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: ActionButton(
              label: 'Đăng chuyến ghép',
              icon: Icons.add_rounded,
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CreateCarpoolTrip(),
                  ),
                );
                if (mounted && repo.user != null) await load();
              },
            ),
          ),
        if (!mine && !driver)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _searchBox(),
                const SizedBox(height: 12),
                ActionButton(
                  label: 'Tìm chuyến',
                  onPressed: loading ? null : () => load(),
                ),
              ],
            ),
          ),
        if (loading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Notice(
                  message: error!,
                  icon: Icons.cloud_off_rounded,
                  error: true,
                ),
                const SizedBox(height: 12),
                ActionButton(
                  label: 'Thử lại',
                  secondary: true,
                  onPressed: () => load(targetPage: page),
                ),
              ],
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    mine
                        ? 'Chỗ của bạn'
                        : driver
                        ? 'Chuyến tôi đăng'
                        : 'Danh sách chuyến',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Làm mới',
                  onPressed: () => load(targetPage: page),
                  icon: const Icon(Icons.refresh_rounded, color: muted),
                ),
              ],
            ),
          ),
          const Divider(),
          if (rows.isEmpty)
            EmptyState(
              mine
                  ? 'Chưa đặt chỗ'
                  : driver
                  ? 'Chưa đăng chuyến'
                  : 'Chưa có chuyến',
              mine
                  ? 'Bạn chưa đặt chỗ nào.'
                  : driver
                  ? 'Bạn chưa đăng chuyến nào.'
                  : 'Chưa có chuyến phù hợp. Thử thay đổi điểm đi hoặc điểm đến.',
              icon: Icons.event_seat_outlined,
            ),
          for (final row in rows) ...[
            switch (row) {
              CarpoolTrip() => CarpoolTripCard(
                row,
                onOpen: () => openTrip(row.id),
              ),
              CarpoolBooking() => CarpoolBookingCard(
                row,
                onOpen: () => openTrip(row.tripId, row),
              ),
              _ => const SizedBox.shrink(),
            },
            const Divider(indent: 16),
          ],
          if (page > 0 || hasNext)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: page > 0
                        ? () => load(targetPage: page - 1)
                        : null,
                    child: const Text('Trang trước'),
                  ),
                  Text(
                    'Trang ${page + 1}',
                    style: const TextStyle(color: muted),
                  ),
                  TextButton(
                    onPressed: hasNext
                        ? () => load(targetPage: page + 1)
                        : null,
                    child: const Text('Trang sau'),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// One of two underlined tabs at the top of the carpool list.
class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.selected, this.onTap});
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.fromLTRB(2, 13, 2, 11),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? brandGreen : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: selected ? ink : muted,
          ),
        ),
      ),
    ),
  );
}

class CarpoolDetail extends ConsumerStatefulWidget {
  const CarpoolDetail({super.key, required this.id, this.booking});
  final CarpoolBooking? booking;
  final int id;
  @override
  ConsumerState<CarpoolDetail> createState() => _CarpoolDetailState();
}

class _CarpoolDetailState extends ConsumerState<CarpoolDetail> {
  CarpoolTrip? trip;
  List<CarpoolBooking> passengers = [];
  bool loading = true, acting = false;
  String? error;
  late Place? pickup = widget.booking?.pickup;
  late CarpoolBooking? confirmedBooking = widget.booking;
  late int seats = widget.booking?.seats ?? 1;
  CarpoolRepository get repo => ref.read(carpoolRepositoryProvider);
  bool get owner =>
      '${trip?.driver['id']}' == repo.user?.id &&
      repo.user?.role == AppRole.driver;
  @override
  void initState() {
    super.initState();
    Future.microtask(load);
  }

  Future<void> load() async {
    if (!mounted) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await repo.detail(widget.id);
      final mine =
          '${result.driver['id']}' == repo.user?.id &&
          repo.user?.role == AppRole.driver;
      final people = mine
          ? await repo.passengers(widget.id)
          : <CarpoolBooking>[];
      if (mounted) {
        setState(() {
          trip = result;
          passengers = people;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = _message(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> perform(Future<void> Function() action) async {
    if (!mounted || acting) return;
    setState(() => acting = true);
    try {
      await action();
    } catch (e) {
      if (!mounted) return;
      // Refresh replaces the button, so report failures from the page itself.
      showFailure(context, e);
      if (e is CarpoolFailure &&
          (e.code == 'TRIP_NOT_OPEN' || e.code == 'TRIP_DEPARTED') &&
          ModalRoute.of(context)?.isCurrent == true &&
          Navigator.canPop(context)) {
        Navigator.pop(context); // openTrip reloads the filtered list.
        return;
      }
    }
    if (mounted && repo.user != null) await load();
    if (mounted) setState(() => acting = false);
  }

  bool get _editable =>
      confirmedBooking == null && !acting && (trip?.canBook ?? false);

  Future<void> _book(CarpoolTrip t) async {
    if (!await confirm(
      context,
      'Đặt $seats chỗ?',
      'Tổng tiền ${money(seats * t.price)} · Điểm đón: ${pickup!.label}',
    )) {
      return;
    }
    await perform(() async {
      final booking = await repo.book(t.id, seats, pickup!);
      if (mounted) {
        setState(() => confirmedBooking = booking);
      }
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Đặt chỗ thành công'),
            content: Text(
              'Mã đặt chỗ #${booking.id}\n${booking.seats} chỗ · ${money(booking.totalPrice)}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Đóng'),
              ),
            ],
          ),
        );
      }
    });
  }

  /// Total and the booking button stay in reach at the bottom.
  Widget _bookingBar(CarpoolTrip t) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    child: Row(
      children: [
        Flexible(
          flex: 2,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tổng, $seats chỗ',
                style: const TextStyle(color: muted, fontSize: 13),
              ),
              Text(
                money(seats * t.price),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 3,
          child: ActionButton(
            label: 'Xác nhận đặt chỗ',
            onPressed: !_editable || pickup == null || seats > t.seats
                ? null
                : () => _book(t),
          ),
        ),
      ],
    ),
  );

  Widget _bookingSection(CarpoolTrip t) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 24),
      const SectionTitle('Đặt chỗ'),
      _SettingRow(
        title: 'Số chỗ',
        trailing: _SeatStepper(
          value: seats,
          onChanged: _editable ? (v) => setState(() => seats = v) : null,
        ),
      ),
      const Divider(),
      _SettingRow(
        title: 'Điểm đón',
        value: pickup?.label ?? 'Chọn điểm đón',
        placeholder: pickup == null,
        onTap: !_editable
            ? null
            : () async {
                final point = await chooseCarpoolPlace(
                  context,
                  'Điểm đón',
                  pickup,
                );
                if (mounted && point != null) {
                  setState(() => pickup = point);
                }
              },
      ),
      const Divider(),
      if (confirmedBooking != null) ...[
        const SizedBox(height: 12),
        Notice(
          message:
              'Bạn đã đặt ${confirmedBooking!.seats} chỗ · Mã #${confirmedBooking!.id}',
          icon: Icons.check_circle_outline_rounded,
        ),
      ],
      if (!t.canBook) ...[
        const SizedBox(height: 12),
        const Notice(message: 'Chuyến không còn nhận đặt chỗ.'),
      ],
      if (t.canBook && seats > t.seats) ...[
        const SizedBox(height: 12),
        Notice(
          message: 'Chỉ còn ${t.seats} chỗ. Vui lòng chọn lại.',
          icon: Icons.error_outline_rounded,
          error: true,
        ),
      ],
    ],
  );

  Widget _passengerSection(CarpoolTrip t) {
    final moving = t.status == 'IN_PROGRESS';
    final next = passengers
        .where((b) => b.status == 'CONFIRMED')
        .firstOrNull
        ?.id;
    final picked = passengers.where((b) => b.status == 'PICKED_UP').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        if (t.canStart)
          ActionButton(
            label: 'Bắt đầu chuyến',
            onPressed: acting
                ? null
                : () async {
                    if (await confirm(
                      context,
                      'Bắt đầu chuyến?',
                      'Chuyến sẽ ngừng nhận đặt chỗ mới.',
                    )) {
                      await perform(() async {
                        await repo.start(t.id);
                      });
                    }
                  },
          ),
        const SizedBox(height: 16),
        SectionTitle(
          'Hành khách và điểm đón',
          trailing: passengers.isEmpty || !moving
              ? null
              : Text(
                  'Đã đón $picked/${passengers.length}',
                  style: const TextStyle(color: muted, fontSize: 13),
                ),
        ),
        if (passengers.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Chưa có hành khách đặt chỗ.',
              style: TextStyle(color: muted),
            ),
          ),
        for (final (i, b) in passengers.indexed) ...[
          _PassengerStop(
            index: i + 1,
            booking: b,
            current: moving && b.id == next,
            onPickedUp: moving && b.status == 'CONFIRMED' && !acting
                ? () async {
                    if (await confirm(
                      context,
                      'Xác nhận đã đón?',
                      '${b.passenger['fullName']} đã lên xe?',
                    )) {
                      await perform(() async {
                        await repo.pickup(b.id);
                      });
                    }
                  }
                : null,
            showPickUp: moving && b.status == 'CONFIRMED',
          ),
          const Divider(),
        ],
        if (moving) ...[
          const SizedBox(height: 20),
          ActionButton(
            label: 'Hoàn thành chuyến',
            secondary: true,
            onPressed: acting
                ? null
                : () async {
                    if (await confirm(
                      context,
                      'Hoàn thành chuyến?',
                      'Khách chưa lên xe vẫn giữ trạng thái đã xác nhận.',
                    )) {
                      await perform(() async {
                        await repo.complete(t.id);
                      });
                    }
                  },
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(carpoolChangesProvider);
    if (repo.user == null) {
      return BragPage(
        title: 'Phiên đăng nhập',
        logout: false,
        child: Center(
          child: TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đăng nhập lại'),
          ),
        ),
      );
    }
    final t = trip;
    final booking = t != null && !owner && repo.user?.role == AppRole.passenger;
    return BragPage(
      title: 'Chuyến ghép #${widget.id}',
      logout: false,
      bottom: booking && error == null ? _bookingBar(t) : null,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: RefreshIndicator(
            onRefresh: load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (loading && t == null)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (error != null) ...[
                  Notice(
                    message: error!,
                    icon: Icons.cloud_off_rounded,
                    error: true,
                  ),
                  const SizedBox(height: 12),
                  ActionButton(label: 'Thử lại', onPressed: load),
                ] else if (t != null) ...[
                  CarpoolTripCard(t),
                  if (ref.watch(mapTilesProvider) &&
                      ref.watch(goongProvider).configured) ...[
                    CarpoolItinerary(
                      key: ValueKey((t, confirmedBooking?.pickup ?? pickup)),
                      trip: t,
                      owner: owner,
                      stops: [
                        if (owner) ...[
                          for (final b in passengers)
                            if (b.status == 'CONFIRMED')
                              (
                                name:
                                    b.passenger['fullName']?.toString() ??
                                    'Khách #${b.id}',
                                place: b.pickup,
                              ),
                        ] else if ((confirmedBooking?.pickup ?? pickup)
                            case final point?)
                          (name: 'Đón bạn', place: point),
                      ],
                    ),
                  ],
                  if (owner)
                    _passengerSection(t)
                  else if (repo.user?.role == AppRole.passenger)
                    _bookingSection(t),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A labelled row on the trip page: a value to change, or a control.
class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.title,
    this.value,
    this.placeholder = false,
    this.trailing,
    this.onTap,
  });
  final String title;
  final String? value;
  final bool placeholder;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (value case final text?)
                    Text(
                      text,
                      style: TextStyle(
                        fontSize: 14,
                        color: placeholder && onTap != null
                            ? brandGreen
                            : muted,
                        fontWeight: placeholder
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                ],
              ),
            ),
            trailing ??
                (onTap == null
                    ? const SizedBox.shrink()
                    : const Icon(Icons.chevron_right_rounded, color: muted)),
          ],
        ),
      ),
    ),
  );
}

/// − n + for the number of seats (1 to 8).
class _SeatStepper extends StatelessWidget {
  const _SeatStepper({required this.value, this.onChanged});
  final int value;
  final ValueChanged<int>? onChanged;
  @override
  Widget build(BuildContext context) {
    final style = IconButton.styleFrom(
      minimumSize: const Size(40, 40),
      fixedSize: const Size(40, 40),
      padding: EdgeInsets.zero,
    );
    return Semantics(
      label: 'Số chỗ: $value',
      child: Container(
        height: 42,
        decoration: BoxDecoration(
          border: Border.all(color: line),
          borderRadius: BorderRadius.circular(radiusControl),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Bớt một chỗ',
              style: style,
              icon: const Icon(Icons.remove_rounded, size: 20),
              onPressed: onChanged != null && value > 1
                  ? () => onChanged!(value - 1)
                  : null,
            ),
            SizedBox(
              width: 28,
              child: Text(
                '$value',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Thêm một chỗ',
              style: style,
              icon: const Icon(Icons.add_rounded, size: 20),
              onPressed: onChanged != null && value < 8
                  ? () => onChanged!(value + 1)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// A passenger on the driver's pickup list, numbered in pickup order.
class _PassengerStop extends StatelessWidget {
  const _PassengerStop({
    required this.index,
    required this.booking,
    required this.current,
    required this.showPickUp,
    this.onPickedUp,
  });
  final int index;
  final CarpoolBooking booking;
  final bool current, showPickUp;
  final Future<void> Function()? onPickedUp;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final name = b.passenger['fullName']?.toString() ?? 'Khách #${b.id}';
    final phone = b.passenger['phone']?.toString();
    final picked = b.status == 'PICKED_UP';
    final cancelled = b.status == 'CANCELLED';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: picked
                  ? softFill
                  : current
                  ? brandGreen
                  : Colors.white,
              border: picked || current
                  ? null
                  : Border.all(color: line, width: 1.5),
            ),
            child: picked
                ? const Icon(Icons.check_rounded, size: 16, color: ink)
                : Text(
                    '$index',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: current ? Colors.white : muted,
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$name, ${b.seats} chỗ',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: picked || cancelled ? muted : ink,
                        ),
                      ),
                    ),
                    Text(
                      money(b.totalPrice),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: picked || cancelled ? muted : ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  b.pickup.meetingLabel,
                  style: TextStyle(fontSize: 14, color: current ? ink : muted),
                ),
                if (b.pickedUpAt case final at?)
                  Text(
                    'Đã đón · ${dateLabel(at)}',
                    style: const TextStyle(color: muted, fontSize: 12),
                  )
                else if (!showPickUp) ...[
                  const SizedBox(height: 4),
                  StatusBadge(
                    carpoolStatus(b.status),
                    error: cancelled,
                    neutral: picked,
                  ),
                ],
                if (showPickUp) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (phone != null && phone.isNotEmpty) ...[
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(48, 44),
                            textStyle: const TextStyle(
                              fontFamily: 'BeVietnamPro',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: () async {
                            try {
                              await contactPhone(phone);
                            } catch (e) {
                              if (context.mounted) showFailure(context, e);
                            }
                          },
                          icon: const Icon(Icons.call_outlined, size: 18),
                          label: const Text('Gọi'),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: ActionButton(
                          label: 'Đã đón $name',
                          secondary: !current,
                          onPressed: onPickedUp,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CreateCarpoolTrip extends ConsumerStatefulWidget {
  const CreateCarpoolTrip({super.key});
  @override
  ConsumerState<CreateCarpoolTrip> createState() => _CreateCarpoolTripState();
}

class _CreateCarpoolTripState extends ConsumerState<CreateCarpoolTrip> {
  final form = GlobalKey<FormState>();
  final seats = TextEditingController(text: '3'),
      price = TextEditingController(text: '120000');
  Place? origin, destination;
  DateTime departure = DateTime.now().add(const Duration(days: 1));
  String? validation;
  @override
  void dispose() {
    seats.dispose();
    price.dispose();
    super.dispose();
  }

  Future<void> _choose(bool isOrigin) async {
    final point = await chooseCarpoolPlace(
      context,
      isOrigin ? 'Điểm đi' : 'Điểm đến',
      isOrigin ? origin : destination,
    );
    if (mounted && point != null) {
      setState(() {
        if (isOrigin) {
          origin = point;
        } else {
          destination = point;
        }
      });
    }
  }

  Future<void> _chooseTime() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: departure,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(departure),
    );
    if (time != null && mounted) {
      setState(
        () => departure = DateTime(
          day.year,
          day.month,
          day.day,
          time.hour,
          time.minute,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => BragPage(
    title: 'Đăng chuyến ghép',
    logout: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              RouteBox(
                pickup: _PlaceRow(
                  label: 'Điểm đi',
                  place: origin,
                  onTap: () => _choose(true),
                ),
                destination: _PlaceRow(
                  label: 'Điểm đến',
                  place: destination,
                  destination: true,
                  onTap: () => _choose(false),
                ),
              ),
              const SizedBox(height: 12),
              Material(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(radiusCard),
                  side: const BorderSide(color: line),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _chooseTime,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          size: 20,
                          color: muted,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Khởi hành',
                                style: TextStyle(color: muted, fontSize: 12),
                              ),
                              Text(
                                dateLabel(departure),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: muted),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: seats,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Số chỗ (1–8)'),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return n == null || n < 1 || n > 8
                      ? 'Số chỗ từ 1 đến 8'
                      : null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Giá mỗi chỗ (VND)',
                ),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return n == null || n < 0
                      ? 'Giá là số nguyên VND không âm'
                      : null;
                },
              ),
              const SizedBox(height: 20),
              if (validation != null) ...[
                Notice(
                  message: validation!,
                  icon: Icons.error_outline_rounded,
                  error: true,
                ),
                const SizedBox(height: 12),
              ],
              ActionButton(
                label: 'Đăng chuyến',
                onPressed: () async {
                  if (!form.currentState!.validate()) return;
                  if (origin == null || destination == null) {
                    setState(() => validation = 'Chọn điểm đi và điểm đến.');
                    return;
                  }
                  if (departure.isBefore(
                    DateTime.now().add(const Duration(minutes: 30)),
                  )) {
                    setState(
                      () => validation =
                          'Giờ khởi hành phải sau hiện tại ít nhất 30 phút.',
                    );
                    return;
                  }
                  final trip = await ref
                      .read(carpoolRepositoryProvider)
                      .create(
                        origin!,
                        destination!,
                        departure,
                        int.parse(seats.text),
                        int.parse(price.text),
                      );
                  if (context.mounted) {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => CarpoolDetail(id: trip.id),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A start or end point of a new trip, inside a [RouteBox].
class _PlaceRow extends StatelessWidget {
  const _PlaceRow({
    required this.label,
    required this.place,
    required this.onTap,
    this.destination = false,
  });
  final String label;
  final Place? place;
  final VoidCallback onTap;
  final bool destination;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        child: Row(
          children: [
            SizedBox(
              width: 14,
              child: Center(child: RouteDot(destination: destination)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                  Text(
                    place?.label ?? 'Chọn ${label.toLowerCase()}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: place == null ? brandGreen : ink,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: muted),
          ],
        ),
      ),
    ),
  );
}

Future<Place?> chooseCarpoolPlace(
  BuildContext context,
  String title,
  Place? current,
) {
  final container = ProviderScope.containerOf(context);
  if (container.read(mapTilesProvider) &&
      container.read(goongProvider).configured) {
    return Navigator.push<Place>(
      context,
      MaterialPageRoute(builder: (_) => _PoolPicker(title, current)),
    );
  }
  return _manualPlace(context, title, current);
}

Future<Place?> _manualPlace(
  BuildContext context,
  String title,
  Place? current,
) => showDialog<Place>(
  context: context,
  builder: (_) => _CarpoolPlaceDialog(title: title, current: current),
);

class _PoolPicker extends ConsumerStatefulWidget {
  const _PoolPicker(this.title, this.current);
  final String title;
  final Place? current;
  @override
  ConsumerState<_PoolPicker> createState() => _PoolPickerState();
}

class _PoolPickerState extends ConsumerState<_PoolPicker> {
  late Place? point = widget.current;
  Place? gps;
  int version = 0;
  bool editing = false, busy = false;
  void select(Place p) {
    FocusScope.of(context).unfocus();
    setState(() {
      ++version;
      point = p;
      busy = false;
      editing = false;
    });
  }

  Future<void> pin(Place p) async {
    select(p);
    final id = version;
    setState(() => busy = true);
    var result = p;
    try {
      result = await ref.read(goongProvider).describePin(p);
    } catch (_) {
      /* Keep exact pin. */
    }
    if (mounted && id == version) select(result);
  }

  Future<void> locate() async {
    final id = ++version;
    setState(() => busy = true);
    try {
      final p = await currentPlace();
      if (mounted && version == id) {
        gps = p;
        await pin(p);
      }
    } catch (e) {
      if (!mounted || id != version) return;
      setState(() => busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_message(e))));
    }
  }

  @override
  Widget build(BuildContext context) => MapScreen(
    showAccount: false,
    sheetSize: .38,
    map: RideMap(
      pickup: point ?? Place.pickup,
      focus: point,
      centerPinLabel: widget.title,
      showPickup: false,
      showRoute: false,
      showDestination: false,
      onTap: pin,
      onCenterPicked: pin,
      scene: MapScene(locate: locate, gps: gps, carpool: true),
    ),
    panel: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        PlaceSearch(
          onSelected: select,
          pickup: widget.title != 'Điểm đến',
          place: point,
          near: gps ?? point,
          onEditingChanged: (value) => setState(() {
            ++version;
            editing = value;
            busy = false;
          }),
        ),
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 10),
        const Text(
          'Kéo bản đồ để đặt ghim tại điểm hẹn.',
          style: TextStyle(color: muted),
        ),
        TextButton(
          onPressed: () async {
            final result = await _manualPlace(context, widget.title, point);
            if (result != null && mounted) select(result);
          },
          child: const Text('Nhập tọa độ'),
        ),
      ],
    ),
    footer: ActionButton(
      label: 'Xác nhận ${widget.title.toLowerCase()}',
      onPressed: busy || editing || point == null
          ? null
          : () async => Navigator.pop(context, point),
    ),
  );
}

class _CarpoolPlaceDialog extends ConsumerStatefulWidget {
  const _CarpoolPlaceDialog({required this.title, this.current});
  final String title;
  final Place? current;
  @override
  ConsumerState<_CarpoolPlaceDialog> createState() =>
      _CarpoolPlaceDialogState();
}

class _CarpoolPlaceDialogState extends ConsumerState<_CarpoolPlaceDialog> {
  final form = GlobalKey<FormState>();
  late final TextEditingController label, lat, lng;
  Place? point;
  @override
  void initState() {
    super.initState();
    point = widget.current;
    label = TextEditingController(text: point?.label);
    lat = TextEditingController(text: point?.lat.toString());
    lng = TextEditingController(text: point?.lng.toString());
  }

  void select(Place p) {
    setState(() {
      point = p;
      label.text = p.label;
      lat.text = '${p.lat}';
      lng.text = '${p.lng}';
    });
  }

  @override
  void dispose() {
    label.dispose();
    lat.dispose();
    lng.dispose();
    super.dispose();
  }

  String? coordinate(String? input, double max) {
    final n = double.tryParse(input ?? '');
    return n == null || !n.isFinite || n.abs() > max
        ? 'Tọa độ từ -$max đến $max'
        : null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PlaceSearch(onSelected: select, pickup: true, place: point),
              const SizedBox(height: 12),
              TextFormField(
                controller: label,
                decoration: const InputDecoration(
                  labelText: 'Tên điểm / địa chỉ',
                ),
                maxLength: 255,
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Nhập địa chỉ hoặc tên điểm đón'
                    : null,
              ),
              TextFormField(
                controller: lat,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Vĩ độ'),
                validator: (v) => coordinate(v, 90),
              ),
              TextFormField(
                controller: lng,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Kinh độ'),
                validator: (v) => coordinate(v, 180),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(
              context,
              Place(
                label.text.trim(),
                double.parse(lat.text),
                double.parse(lng.text),
              ),
            );
          }
        },
        child: const Text('Chọn điểm'),
      ),
    ],
  );
}
