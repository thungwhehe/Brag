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
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${accounts.length} tài khoản',
                        style: const TextStyle(color: muted),
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        textStyle: const TextStyle(
                          fontFamily: 'BeVietnamPro',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: () => context.push('/admin/accounts/create'),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Tạo tài xế'),
                    ),
                  ],
                ),
              ),
              const Divider(),
              if (accounts.isEmpty)
                const EmptyState(
                  'Chưa có tài khoản',
                  'Tạo tài khoản tài xế để bắt đầu.',
                ),
              for (final account in accounts) ...[
                _AccountRow(account),
                const Divider(indent: 68),
              ],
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
    // Normal accounts show only their role; a badge means "look at this".
    final flags = [
      if (!a.active) const StatusBadge('Đã khóa', error: true),
      if (a.role == AppRole.driver && !a.approved)
        const StatusBadge('Chờ duyệt', warning: true),
    ];
    return InkWell(
      onTap: () => context.push('/admin/accounts/${a.id}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            const PersonAvatar(size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    '${a.role.label} · ${a.email}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 13),
                  ),
                  if (flags.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Wrap(spacing: 12, runSpacing: 4, children: flags),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: muted, size: 22),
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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              const SectionTitle('Thông tin tài khoản'),
              const SizedBox(height: 10),
              TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Họ và tên'),
                validator: requiredField,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: email,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: emailValidator,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: phone,
                decoration: const InputDecoration(labelText: 'Số điện thoại'),
                validator: phoneValidator,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 14),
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
              const SizedBox(height: 24),
              const SectionTitle('Thông tin phương tiện'),
              const SizedBox(height: 10),
              TextFormField(
                controller: plate,
                decoration: const InputDecoration(
                  labelText: 'Biển số xe',
                  hintText: '30A-123.45',
                ),
                validator: requiredField,
                textCapitalization: TextCapitalization.characters,
              ),
              const SizedBox(height: 14),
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
              const SizedBox(height: 16),
              const Notice(
                message: 'Tài khoản cần được duyệt trước khi nhận cuốc.',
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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Row(
                children: [
                  const PersonAvatar(size: 56),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          a.role.label,
                          style: const TextStyle(color: muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  StatusBadge(
                    a.active ? 'Đang hoạt động' : 'Đã khóa',
                    error: !a.active,
                  ),
                  if (a.role == AppRole.driver)
                    StatusBadge(
                      a.approved ? 'Đã duyệt' : 'Chờ duyệt',
                      warning: !a.approved,
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Surface(
                padding: 14,
                child: Column(
                  children: [
                    InfoRow('Email', a.email),
                    InfoRow('Số điện thoại', a.phone),
                    if (a.role == AppRole.driver) ...[
                      InfoRow('Loại phương tiện', a.vehicle),
                      if (a.plate.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Biển số xe',
                                  style: TextStyle(color: muted),
                                ),
                              ),
                              LicensePlate(a.plate),
                            ],
                          ),
                        ),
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
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              if (repo.rides.isEmpty)
                const EmptyState(
                  'Chưa có chuyến đi',
                  'Các chuyến đi sẽ xuất hiện tại đây.',
                ),
              for (final r in repo.rides) ...[
                InkWell(
                  onTap: () => context.push('/admin/rides/${r.id}'),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(
                              r.id,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                dateLabel(r.createdAt),
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            StatusBadge(
                              r.status.label,
                              error: r.status == RideStatus.cancelled,
                              neutral: r.status == RideStatus.completed,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        RouteSummary(from: r.pickup, to: r.destination),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                repo.account(r.passengerId)?.name ??
                                    'Hành khách',
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Text(
                              money(r.estimate.fare),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: muted,
                              size: 20,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(),
              ],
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
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.id, style: Theme.of(context).textTheme.titleLarge),
                      Text(
                        dateLabel(r.createdAt),
                        style: const TextStyle(color: muted),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: StatusBadge(
                    r.status.label,
                    error: r.status == RideStatus.cancelled,
                    neutral: r.status == RideStatus.completed,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            RouteSummary(from: r.pickup, to: r.destination),
            const SizedBox(height: 20),
            Surface(
              padding: 14,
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
            const SizedBox(height: 12),
            FareCard(r.estimate),
          ],
        ),
      ),
    );
  }
}
