import 'dart:async';

import 'package:bragapp/features/auth/auth_screen.dart';

/// Runs before every test file in this folder.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // The login hero's gradient loops forever, so pumpAndSettle would never
  // return. The one-off trip animation still plays.
  authHeroFlows = false;
  await testMain();
}
