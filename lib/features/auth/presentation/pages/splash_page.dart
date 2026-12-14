import 'package:compting/core/router/route_paths.dart';
import 'package:compting/core/widgets/compting_splash_view.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Halaman Splash Screen yang menunggu pemulihan sesi auth lalu menjalankan
/// transisi Smart Animate (Hero) menuju halaman Login atau langsung ke Beranda.
class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> {
  bool _minDurationElapsed = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 650), () {
      if (!mounted) return;
      _minDurationElapsed = true;
      _tryNavigate();
    });
  }

  void _tryNavigate() {
    if (_navigated || !_minDurationElapsed || !mounted) return;
    final authState = ref.read(authControllerProvider);
    if (authState.isLoading) return;

    _navigated = true;
    final user = authState.valueOrNull;
    if (user != null) {
      context.go(RoutePaths.home);
    } else {
      context.pushReplacement(RoutePaths.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authControllerProvider, (_, next) {
      if (!next.isLoading) {
        _tryNavigate();
      }
    });

    return const CompTingSplashView();
  }
}
