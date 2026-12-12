import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/models.dart';
import '../../core/ui/ride_map.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

class AdminNavigation extends StatelessWidget {
  const AdminNavigation(this.index, {super.key});
  final int index;
  @override
  Widget build(BuildContext context) => MediaQuery.sizeOf(context).width >= 1024
      ? NavigationRail(
          extended: true,
          selectedIndex: index,
          onDestinationSelected: (i) =>
              context.go(i == 0 ? '/admin/accounts' : '/admin/rides'),
          destinations: const [
            NavigationRailDestination(
              icon: Icon(Icons.people_outline),
              label: Text('Tài khoản'),
            ),
            NavigationRailDestination(
              icon: Icon(Icons.route_outlined),
              label: Text('Chuyến đi'),
            ),
          ],
        )
      : NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) =>
              context.go(i == 0 ? '/admin/accounts' : '/admin/rides'),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.people_outline),
              label: 'Tài khoản',
            ),
            NavigationDestination(
              icon: Icon(Icons.route_outlined),
              label: 'Chuyến đi',
            ),
          ],
        );
}

class AdminAccounts extends ConsumerWidget {
  const AdminAccounts({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(dataProvider).repo.accounts;
    return BragPage(
      title: 'Quản lý tài khoản',
      bottom: const AdminNavigation(0),
      adaptiveNavigation: true,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 16,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Danh sách tài khoản',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${accounts.length} tài khoản',
                        style: const TextStyle(color: muted),
                      ),
                    ],
                  ),
                  FilledButton.icon(
                    onPressed: () => context.push('/admin/accounts/create'),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Tạo tài xế'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (accounts.isEmpty)
                const EmptyState(
                  'Chưa có tài khoản',
                  'Tạo tài khoản tài xế để bắt đầu.',
                ),
              if (accounts.isNotEmpty)
                Surface(
                  outlined: true,
                  padding: 0,
                  child: Column(
                    children: [
                      for (var i = 0; i < accounts.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        _AccountRow(accounts[i]),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow(this.account);
  final Account account;
  @override
  Widget build(BuildContext context) {
    final a = account;
    return InkWell(
      onTap: () => context.push('/admin/accounts/${a.id}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: canvas,
              foregroundColor: ink,
              child: Text(a.name.characters.first),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    a.email,
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      StatusBadge(a.role.label, neutral: true),
                      StatusBadge(
                        a.active ? 'Đang hoạt động' : 'Đã khóa',
                        error: !a.active,
                        neutral: a.active,
                      ),
                      if (a.role == AppRole.driver)
                        StatusBadge(
                          a.approved ? 'Đã duyệt' : 'Chờ duyệt',
                          warning: !a.approved,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: muted, size: 20),
          ],
        ),
      ),
    );
  }
}

class CreateDriver extends ConsumerStatefulWidget {
  const CreateDriver({super.key});
  @override
  ConsumerState<CreateDriver> createState() => _CreateDriverState();
}

class _CreateDriverState extends ConsumerState<CreateDriver> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      email = TextEditingController(),
      phone = TextEditingController(),
      password = TextEditingController(),
      plate = TextEditingController();
  VehicleType vehicle = VehicleType.car4;
  bool obscure = true;
  @override
  void dispose() {
    for (final c in [name, email, phone, password, plate]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BragPage(
    title: 'Tạo tài khoản tài xế',
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Thông tin tài khoản',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Họ và tên'),
                validator: requiredField,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: email,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: emailValidator,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: phone,
                decoration: const InputDecoration(labelText: 'Số điện thoại'),
                validator: phoneValidator,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: password,
                obscureText: obscure,
                enableSuggestions: false,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'Mật khẩu ban đầu',
                  suffixIcon: IconButton(
                    tooltip: obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                    onPressed: () => setState(() => obscure = !obscure),
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: passwordValidator,
              ),
              const SizedBox(height: 28),
              const Text(
                'Thông tin phương tiện',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: plate,
                decoration: const InputDecoration(
                  labelText: 'Biển số xe',
                  hintText: '30A-123.45',
                ),
                validator: requiredField,
                textCapitalization: TextCapitalization.characters,
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<VehicleType>(
                initialValue: vehicle,
                decoration: const InputDecoration(
                  labelText: 'Loại phương tiện',
                ),
                items: VehicleType.values
                    .map(
                      (v) => DropdownMenuItem(value: v, child: Text(v.label)),
                    )
                    .toList(),
                onChanged: (v) => setState(() => vehicle = v!),
              ),
              const SizedBox(height: 20),
              const Text(
                'Tài khoản cần được duyệt trước khi nhận cuốc.',
                style: TextStyle(color: muted),
              ),
              const SizedBox(height: 24),
              ActionButton(
                label: 'Tạo tài khoản',
                onPressed: () async {
                  if (!form.currentState!.validate()) return;
                  await ref
                      .read(repositoryProvider)
                      .createDriver(
                        name: name.text,
                        email: email.text,
                        phone: phone.text,
                        password: password.text,
                        plate: plate.text,
                        vehicle: vehicle.label,
                      );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Đã tạo tài khoản tài xế.')),
                    );
                    context.pop();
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

class AccountDetail extends ConsumerWidget {
  const AccountDetail(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(dataProvider).repo, a = repo.account(id);
    if (a == null) {
      return const BragPage(
        title: 'Chi tiết tài khoản',
        child: EmptyState(
          'Không tìm thấy tài khoản',
          'Tài khoản có thể không còn khả dụng.',
        ),
      );
    }
    return BragPage(
      title: 'Chi tiết tài khoản',
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Surface(
                outlined: true,
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: brandGreen,
                      foregroundColor: Colors.white,
                      child: Text(
                        a.name.characters.first,
                        style: const TextStyle(fontSize: 28),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      a.name,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(a.role.label),
                    const SizedBox(height: 12),
                    StatusBadge(
                      a.active ? 'Đang hoạt động' : 'Đã khóa',
                      error: !a.active,
                    ),
                    if (a.role == AppRole.driver) ...[
                      const SizedBox(height: 8),
                      StatusBadge(
                        a.approved ? 'Đã duyệt' : 'Chờ duyệt',
                        warning: !a.approved,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Surface(
                outlined: true,
                child: Column(
                  children: [
                    InfoRow('Email', a.email),
                    InfoRow('Số điện thoại', a.phone),
                    if (a.role == AppRole.driver) ...[
                      InfoRow('Loại phương tiện', a.vehicle),
                      InfoRow('Biển số xe', a.plate),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              if (a.role == AppRole.driver && !a.approved) ...[
                ActionButton(
                  label: 'Duyệt tài xế',
                  onPressed: () async {
                    if (await confirm(
                      context,
                      'Duyệt tài xế?',
                      'Bạn đã kiểm tra thông tin tài khoản và phương tiện?',
                    )) {
                      await repo.approve(id);
                    }
                  },
                ),
                const SizedBox(height: 12),
              ],
              ActionButton(
                label: a.active ? 'Khóa tài khoản' : 'Mở tài khoản',
                secondary: true,
                destructive: a.active,
                onPressed: () async {
                  if (await confirm(
                    context,
                    a.active ? 'Khóa tài khoản?' : 'Mở tài khoản?',
                    a.active
                        ? 'Tài khoản sẽ không thể tiếp tục sử dụng ứng dụng.'
                        : 'Cho phép tài khoản đăng nhập trở lại.',
                  )) {
                    await repo.setActive(id, !a.active);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AdminRides extends ConsumerWidget {
  const AdminRides({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(dataProvider).repo;
    return BragPage(
      title: 'Lịch sử chuyến đi',
      bottom: const AdminNavigation(1),
      adaptiveNavigation: true,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (repo.rides.isEmpty)
                const EmptyState(
                  'Chưa có chuyến đi',
                  'Các chuyến đi sẽ xuất hiện tại đây.',
                ),
              ...repo.rides.map(
                (r) => Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Card(
                    margin: EdgeInsets.zero,
                    color: Colors.white,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => context.push('/admin/rides/${r.id}'),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  r.id,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                StatusBadge(
                                  r.status.label,
                                  error: r.status == RideStatus.cancelled,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              dateLabel(r.createdAt),
                              style: const TextStyle(
                                color: muted,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 16),
                            RouteSummary(from: r.pickup, to: r.destination),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    repo.account(r.passengerId)?.name ??
                                        'Hành khách',
                                    style: const TextStyle(color: muted),
                                  ),
                                ),
                                Text(
                                  money(r.estimate.fare),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Icon(Icons.chevron_right),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AdminRideDetail extends ConsumerWidget {
  const AdminRideDetail(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(dataProvider).repo,
        r = ref
            .watch(dataProvider)
            .repo
            .rides
            .where((r) => r.id == id)
            .firstOrNull;
    if (r == null) {
      return const BragPage(
        title: 'Chi tiết chuyến đi',
        child: EmptyState(
          'Không tìm thấy chuyến',
          'Hãy kiểm tra lại mã chuyến.',
        ),
      );
    }
    final driver = r.driverId == null ? null : repo.account(r.driverId!);
    return BragPage(
      title: 'Chi tiết chuyến đi',
      child: MapPanel(
        map: RideMap(
          pickup: r.pickup,
          destination: r.destination,
          vehicleType: r.estimate.vehicleType,
        ),
        panel: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.id, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  StatusBadge(
                    r.status.label,
                    error: r.status == RideStatus.cancelled,
                  ),
                  const SizedBox(height: 8),
                  Text(dateLabel(r.createdAt)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Surface(
              child: RouteSummary(from: r.pickup, to: r.destination),
            ),
            const SizedBox(height: 16),
            Surface(
              child: Column(
                children: [
                  InfoRow(
                    'Hành khách',
                    repo.account(r.passengerId)?.name ?? '—',
                  ),
                  InfoRow('Tài xế', driver?.name ?? 'Chưa có tài xế'),
                  if (driver != null) InfoRow('Biển số', driver.plate),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FareCard(r.estimate),
          ],
        ),
      ),
    );
  }
}
