import 'package:compting/app.dart';
import 'package:compting/core/config/app_env.dart';
import 'package:compting/core/services/notification_service.dart';
import 'package:compting/core/theme/app_theme.dart';
import 'package:compting/core/widgets/compting_splash_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  if (!AppEnv.isSupabaseConfigured) {
    runApp(const _MissingConfigApp());
    return;
  }

  runApp(const _CompTingBootstrap());
}

class _CompTingBootstrap extends StatefulWidget {
  const _CompTingBootstrap();

  @override
  State<_CompTingBootstrap> createState() => _CompTingBootstrapState();
}

class _CompTingBootstrapState extends State<_CompTingBootstrap> {
  bool _ready = false;
  Object? _initError;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      await Future.wait([
        initializeDateFormatting('id_ID'),
        Supabase.initialize(
          url: AppEnv.supabaseUrl,
          publishableKey: AppEnv.supabaseAnonKey,
        ),
      ]);
      if (!mounted) return;
      setState(() => _ready = true);
      Future<void>.delayed(const Duration(seconds: 2), () {
        NotificationService.instance.init();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _initError = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) {
      return const ProviderScope(child: CompTingApp());
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: CompTingSplashView(
        enableHero: false,
        errorMessage: _initError != null
            ? 'Gagal menginisialisasi aplikasi. Periksa koneksi jaringan Anda.'
            : null,
        onRetry: _initError != null
            ? () {
                setState(() => _initError = null);
                _bootstrap();
              }
            : null,
      ),
    );
  }
}

class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_outline_rounded, size: 48, color: Colors.red),
                  SizedBox(height: 16),
                  Text(
                    'Konfigurasi Lingkungan Tidak Lengkap',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Jalankan aplikasi dengan --dart-define=SUPABASE_URL=... dan --dart-define=SUPABASE_ANON_KEY=...',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
