import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/models.dart';
import '../../core/ui/place_search.dart';
import '../../core/ui/ride_map.dart';
import '../../core/ui/widgets.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/vehicle_art.dart';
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
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (user == null) ...[
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xff034c3d), brandGreen],
                          ),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const VehicleArt(VehicleType.car4, width: 110),
                            const SizedBox(height: 12),
                            Text(
                              'Cùng đường, cùng chuyến',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(color: Colors.white),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Đăng nhập bằng tài khoản xe ghép để tìm chuyến hoặc đăng lịch đi.',
                              style: TextStyle(color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (error != null) ...[
                        Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        TextButton(
                          onPressed: restore,
                          child: const Text('Thử kết nối lại'),
                        ),
                      ],
                      Form(
                        key: loginForm,
                        child: Column(
                          children: [
                            TextFormField(
                              controller: email,
                              decoration: const InputDecoration(
                                labelText: 'Email',
                              ),
                              keyboardType: TextInputType.emailAddress,
                              validator: (v) => v == null || !v.contains('@')
                                  ? 'Nhập email hợp lệ'
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: password,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'Mật khẩu',
                              ),
                              validator: (v) => v == null || v.isEmpty
                                  ? 'Nhập mật khẩu'
                                  : null,
                            ),
                            const SizedBox(height: 20),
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
                    ] else ...[
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: brandTint,
                            child: Text(
                              initials(user.name),
                              style: const TextStyle(
                                fontSize: 13,
                                color: brandGreen,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${user.name} · ${user.role.label}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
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
                      if (user.role == AppRole.driver) ...[
                        const SizedBox(height: 12),
                        ActionButton(
                          label: 'Đăng chuyến ghép',
                          onPressed: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const CreateCarpoolTrip(),
                              ),
                            );
                            if (mounted && repo.user != null) await load();
                          },
                        ),
                      ] else if (user.role == AppRole.passenger) ...[
                        const SizedBox(height: 12),
                        SegmentedButton<bool>(
                          showSelectedIcon: false,
                          style: SegmentedButton.styleFrom(
                            selectedBackgroundColor: brandGreen,
                            selectedForegroundColor: Colors.white,
                            backgroundColor: Colors.white,
                            minimumSize: const Size(0, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            textStyle: const TextStyle(
                              fontFamily: 'BeVietnamPro',
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          segments: const [
                            ButtonSegment(
                              value: false,
                              label: Text('Tìm chuyến'),
                            ),
                            ButtonSegment(
                              value: true,
                              label: Text('Chỗ đã đặt'),
                            ),
                          ],
                          selected: {mine},
                          onSelectionChanged: loading
                              ? null
                              : (s) {
                                  setState(() => mine = s.first);
                                  load();
                                },
                        ),
                      ],
                      if (!mine && user.role != AppRole.driver) ...[
                        const SizedBox(height: 16),
                        Surface(
                          outlined: true,
                          padding: 12,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                textInputAction: TextInputAction.next,
                                controller: from,
                                decoration: const InputDecoration(
                                  prefixIcon: Icon(
                                    Icons.radio_button_checked,
                                    size: 20,
                                    color: brandGreen,
                                  ),
                                  labelText: 'Điểm đi',
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: to,
                                textInputAction: TextInputAction.search,
                                onSubmitted: loading ? null : (_) => load(),
                                decoration: const InputDecoration(
                                  prefixIcon: Icon(
                                    Icons.location_on_rounded,
                                    size: 20,
                                    color: ink,
                                  ),
                                  labelText: 'Điểm đến',
                                ),
                              ),
                              const SizedBox(height: 12),
                              ActionButton(
                                label: 'Tìm chuyến',
                                onPressed: loading ? null : () => load(),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (loading)
                        const Center(child: CircularProgressIndicator())
                      else if (error != null) ...[
                        Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        ActionButton(
                          label: 'Thử lại',
                          onPressed: () => load(targetPage: page),
                        ),
                      ] else ...[
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                mine
                                    ? 'Chỗ của bạn'
                                    : user.role == AppRole.driver
                                    ? 'Chuyến tôi đăng'
                                    : 'Danh sách chuyến',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => load(targetPage: page),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Làm mới'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        if (rows.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(32),
                            child: Text(
                              mine
                                  ? 'Bạn chưa đặt chỗ nào.'
                                  : user.role == AppRole.driver
                                  ? 'Bạn chưa đăng chuyến nào.'
                                  : 'Chưa có chuyến phù hợp. Thử thay đổi điểm đi hoặc điểm đến.',
                            ),
                          ),
                        for (final row in rows)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: switch (row) {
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
                          ),
                        if (page > 0 || hasNext)
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              TextButton(
                                onPressed: page > 0
                                    ? () => load(targetPage: page - 1)
                                    : null,
                                child: const Text('Trang trước'),
                              ),
                              Text('Trang ${page + 1}'),
                              TextButton(
                                onPressed: hasNext
                                    ? () => load(targetPage: page + 1)
                                    : null,
                                child: const Text('Trang sau'),
                              ),
                            ],
                          ),
                      ],
                    ],
                  ],
                ),
        ),
      ),
    );
  }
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
    return BragPage(
      title: 'Chuyến ghép #${widget.id}',
      logout: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (loading)
                const Center(child: CircularProgressIndicator())
              else if (error != null) ...[
                Text(error!),
                ActionButton(label: 'Thử lại', onPressed: load),
              ] else if (t != null) ...[
                CarpoolTripCard(t),
                if (ref.watch(mapTilesProvider) &&
                    ref.watch(goongProvider).configured)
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
                const SizedBox(height: 20),
                if (owner) ...[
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
                  const Text(
                    'Hành khách và điểm đón',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                  if (passengers.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Chưa có hành khách đặt chỗ.'),
                    ),
                  for (final b in passengers)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '${b.passenger['fullName']} · ${b.passenger['phone']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text('${b.seats} chỗ · ${money(b.totalPrice)}'),
                            Text(b.pickup.label),
                            Text(
                              '${b.pickup.lat.toStringAsFixed(5)}, ${b.pickup.lng.toStringAsFixed(5)}',
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: StatusBadge(carpoolStatus(b.status)),
                            ),
                            const SizedBox(height: 10),
                            if (b.pickedUpAt != null)
                              Text(dateLabel(b.pickedUpAt!)),
                            if (t.status == 'IN_PROGRESS' &&
                                b.status == 'CONFIRMED')
                              ActionButton(
                                label: 'Đã đón ${b.passenger['fullName']}',
                                onPressed: acting
                                    ? null
                                    : () async {
                                        if (await confirm(
                                          context,
                                          'Xác nhận đã đón?',
                                          '${b.passenger['fullName']} đã lên xe?',
                                        )) {
                                          await perform(() async {
                                            await repo.pickup(b.id);
                                          });
                                        }
                                      },
                              ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (t.status == 'IN_PROGRESS')
                    ActionButton(
                      label: 'Hoàn thành chuyến',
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
                ] else if (repo.user?.role == AppRole.passenger) ...[
                  Text(
                    'Đặt chỗ',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int>(
                    initialValue: seats,
                    decoration: const InputDecoration(labelText: 'Số chỗ'),
                    items: [
                      for (int n = 1; n <= 8; n++)
                        DropdownMenuItem(value: n, child: Text('$n chỗ')),
                    ],
                    onChanged: confirmedBooking != null || acting || !t.canBook
                        ? null
                        : (v) => setState(() => seats = v!),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: confirmedBooking != null || acting || !t.canBook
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
                    icon: const Icon(Icons.place_outlined),
                    label: Text(pickup?.label ?? 'Chọn điểm đón'),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'Tổng tiền',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        money(seats * t.price),
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(color: brandGreen),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ActionButton(
                    label: 'Xác nhận đặt chỗ',
                    onPressed:
                        confirmedBooking != null ||
                            acting ||
                            !t.canBook ||
                            pickup == null ||
                            seats > t.seats
                        ? null
                        : () async {
                            if (!await confirm(
                              context,
                              'Đặt $seats chỗ?',
                              'Tổng tiền ${money(seats * t.price)} · Điểm đón: ${pickup!.label}',
                            )) {
                              return;
                            }
                            await perform(() async {
                              final booking = await repo.book(
                                t.id,
                                seats,
                                pickup!,
                              );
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
                          },
                  ),
                  if (confirmedBooking != null)
                    Text(
                      'Bạn đã đặt ${confirmedBooking!.seats} chỗ · Mã #${confirmedBooking!.id}',
                    ),
                  if (!t.canBook) const Text('Chuyến không còn nhận đặt chỗ.'),
                  if (t.canBook && seats > t.seats)
                    Text('Chỉ còn ${t.seats} chỗ. Vui lòng chọn lại.'),
                ],
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: acting ? null : load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Làm mới trạng thái'),
                ),
              ],
            ],
          ),
        ),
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
            padding: const EdgeInsets.all(20),
            children: [
              for (final isOrigin in [true, false])
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: OutlinedButton.icon(
                    onPressed: () async {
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
                    },
                    icon: const Icon(Icons.place_outlined),
                    label: Text(
                      (isOrigin ? origin : destination)?.label ??
                          (isOrigin ? 'Chọn điểm đi' : 'Chọn điểm đến'),
                    ),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () async {
                  final now = DateTime.now();
                  final day = await showDatePicker(
                    context: context,
                    initialDate: departure,
                    firstDate: DateTime(now.year, now.month, now.day),
                    lastDate: now.add(const Duration(days: 365)),
                  );
                  if (day == null || !context.mounted) return;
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
                },
                icon: const Icon(Icons.schedule),
                label: Text('Khởi hành: ${dateLabel(departure)}'),
              ),
              const SizedBox(height: 12),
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
              const SizedBox(height: 12),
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
              const SizedBox(height: 16),
              if (validation != null)
                Text(
                  validation!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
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
