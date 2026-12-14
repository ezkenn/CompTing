import 'package:compting/core/router/app_router.dart';
import 'package:compting/core/services/offline_sync_provider.dart';
import 'package:compting/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CompTingApp extends ConsumerStatefulWidget {
  const CompTingApp({super.key});

  @override
  ConsumerState<CompTingApp> createState() => _CompTingAppState();
}

class _CompTingAppState extends ConsumerState<CompTingApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(offlineSyncProvider.notifier).syncPending();
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'CompTing — Company Accounting',
      theme: AppTheme.light,
      routerConfig: router,
    );
  }
}
