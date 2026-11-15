import 'package:bragapp/app/app.dart';
import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Signup rejects mismatched passwords then creates an account', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repo = MockBragRepository(
      store: MemorySessionStore(),
      delay: Duration.zero,
    );
    final container = ProviderContainer(
      overrides: [repositoryProvider.overrideWithValue(repo)],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const BragApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go('/register');
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    for (var i = 0; i < 5; i++) {
      await tester.enterText(
        fields.at(i),
        ['Nguyễn An', 'signup@brag.demo', '0912345678', 'Brag@123', 'wrong'][i],
      );
    }
    final submit = find.widgetWithText(FilledButton, 'Tạo tài khoản');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Mật khẩu xác nhận chưa khớp'), findsOneWidget);
    expect(repo.accounts.where((a) => a.email == 'signup@brag.demo'), isEmpty);
    await tester.enterText(fields.at(4), 'Brag@123');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Chào mừng trở lại'), findsOneWidget);
    expect(
      repo.accounts.where((a) => a.email == 'signup@brag.demo'),
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    repo.dispose();
  });
}
