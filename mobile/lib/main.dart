import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = ProviderContainer();
  final user = await container.read(repositoryProvider).restoreSession();
  container.read(sessionProvider.notifier).restore(user);
  runApp(
    UncontrolledProviderScope(container: container, child: const BragApp()),
  );
}
