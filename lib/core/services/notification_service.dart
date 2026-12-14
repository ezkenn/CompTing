import 'package:compting/core/utils/currency_formatter.dart';
import 'package:compting/features/debts/domain/debt_model.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _timeZonesInitialized = false;

  void _ensureTimeZonesInitialized() {
    if (_timeZonesInitialized) return;
    tz.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
    } catch (_) {
      // Fallback ke UTC jika zona waktu tidak tersedia
    }
    _timeZonesInitialized = true;
  }

  Future<void> init() async {
    if (_initialized || kIsWeb) return;

    try {
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const darwinSettings = DarwinInitializationSettings();
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      );

      await _plugin.initialize(settings);

      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();

      _initialized = true;
    } catch (e) {
      debugPrint('Inisialisasi notifikasi lokal dilewati: $e');
    }
  }

  /// Menjadwalkan pengingat H-3, H-1, dan Hari-H pukul 09:00 sesuai spesifikasi.
  Future<void> scheduleDebtReminder(DebtModel debt) async {
    if (!_initialized || !debt.reminderEnabled || debt.isPaid) return;

    try {
      _ensureTimeZonesInitialized();
      final now = DateTime.now();

      final offsets = <(int, String)>[
        (3, 'H-3 Jatuh Tempo'),
        (1, 'Besok Jatuh Tempo'),
        (0, 'Hari Ini Jatuh Tempo'),
      ];

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'compting_debt_reminders',
          'Pengingat Utang & Piutang',
          channelDescription:
              'Notifikasi otomatis H-3, H-1, dan hari jatuh tempo utang/piutang.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );

      final baseTitle = debt.isReimbursement
          ? 'Pengingat Reimbursement'
          : debt.type == DebtType.piutang
              ? 'Pengingat Piutang'
              : 'Pengingat Utang Supplier';

      for (var i = 0; i < offsets.length; i++) {
        final (daysBefore, prefix) = offsets[i];
        final targetDate = debt.dueDate.subtract(Duration(days: daysBefore));
        var scheduled = DateTime(
          targetDate.year,
          targetDate.month,
          targetDate.day,
          9,
          0,
        );

        // Lewati pengingat yang sudah terlewat (kecuali H-0 jika masih hari ini)
        if (!scheduled.isAfter(now)) {
          if (daysBefore == 0) {
            scheduled = now.add(const Duration(minutes: 1));
          } else {
            continue;
          }
        }

        final tzDate = tz.TZDateTime.from(scheduled, tz.local);
        await _plugin.zonedSchedule(
          (debt.notificationId + i) & 0x7fffffff,
          '$baseTitle ($prefix)',
          '${debt.partyName} • ${CurrencyFormatter.format(debt.remainingAmount)}',
          tzDate,
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
    } catch (e) {
      debugPrint('Gagal menjadwalkan notifikasi jatuh tempo: $e');
    }
  }

  Future<void> cancelDebtReminder(DebtModel debt) async {
    if (!_initialized) return;
    try {
      for (var i = 0; i < 3; i++) {
        await _plugin.cancel((debt.notificationId + i) & 0x7fffffff);
      }
    } catch (e) {
      debugPrint('Gagal membatalkan notifikasi: $e');
    }
  }
}
