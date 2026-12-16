import 'dart:io';

import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/services/offline_sync_service.dart';
import 'package:compting/core/utils/currency_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/utils/validators.dart';
import 'package:compting/core/widgets/compting_logo.dart';
import 'package:compting/core/widgets/compting_splash_view.dart';
import 'package:compting/features/admin/presentation/providers/admin_provider.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/auth/presentation/pages/login_page.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/dashboard/presentation/widgets/cashflow_chart_card.dart';
import 'package:compting/features/dashboard/presentation/widgets/summary_metric_card.dart';
import 'package:compting/features/debts/domain/debt_model.dart';
import 'package:compting/features/reports/domain/audit_log_model.dart';
import 'package:compting/features/reports/domain/financial_report_models.dart';
import 'package:compting/features/reports/presentation/widgets/audit_log_tile.dart';
import 'package:compting/features/transactions/domain/account_model.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:compting/features/transactions/presentation/widgets/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  group('QA-01: RBAC & Role Permissions', () {
    test('UserProfile permission flags match specification matrix', () {
      const staf = UserProfile(
        id: 'u1',
        fullName: 'Andi Staf',
        email: 'staf@test.id',
        role: UserRole.staf,
      );
      const finance = UserProfile(
        id: 'u2',
        fullName: 'Budi Finance',
        email: 'fin@test.id',
        role: UserRole.finance,
      );
      const manager = UserProfile(
        id: 'u3',
        fullName: 'Citra Manager',
        email: 'mgr@test.id',
        role: UserRole.manager,
      );
      const admin = UserProfile(
        id: 'u4',
        fullName: 'Dewi Admin',
        email: 'adm@test.id',
        role: UserRole.admin,
      );

      expect(staf.canViewBalances, isFalse);
      expect(staf.canViewReports, isFalse);
      expect(staf.canManageCategories, isFalse);
      expect(staf.canManageMasterData, isFalse);

      expect(finance.canViewBalances, isTrue);
      expect(finance.canViewReports, isTrue);
      expect(finance.canManageCategories, isTrue);
      expect(finance.canManageMasterData, isFalse);

      expect(manager.canViewBalances, isTrue);
      expect(manager.canViewReports, isTrue);
      expect(manager.canManageCategories, isFalse);
      expect(manager.canManageMasterData, isFalse);

      expect(admin.canViewBalances, isTrue);
      expect(admin.canViewReports, isFalse);
      expect(admin.canManageCategories, isTrue);
      expect(admin.canManageMasterData, isTrue);
    });
  });

  group('QA-02: Validators & Input Security Checks', () {
    test('Email, password, amount, and rejection note validators work accurately', () {
      expect(AppValidators.email(''), isNotNull);
      expect(AppValidators.email('invalid-email'), isNotNull);
      expect(AppValidators.email('staf@perusahaan.co.id'), isNull);

      expect(AppValidators.password('1234567'), isNotNull);
      expect(AppValidators.password('12345678'), isNull);

      expect(AppValidators.positiveAmount('0'), isNotNull);
      expect(AppValidators.positiveAmount('150.000'), isNull);

      expect(AppValidators.rejectionNote('abc'), isNotNull);
      expect(AppValidators.rejectionNote('Foto struk buram'), isNull);
    });

    test('CurrencyFormatter parses formatted Rupiah accurately', () {
      expect(CurrencyFormatter.parse('1.250.000'), 1250000);
      expect(CurrencyFormatter.parse('Rp 500.000'), 500000);
      expect(CurrencyFormatter.parse(''), 0);
    });

    test('sanitizePostgrestSearch strips injection operators (, () * % quotes)', () {
      expect(
        AppValidators.sanitizePostgrestSearch('kertas,status.eq.approved'),
        'kertas status.eq.approved',
      );
      expect(
        AppValidators.sanitizePostgrestSearch('test*(or(id.neq.1))%'),
        'test or id.neq.1',
      );
    });

    test('taxRate validator enforces 0-100% bounds', () {
      expect(AppValidators.taxRate('11'), isNull);
      expect(AppValidators.taxRate('0.5'), isNull);
      expect(AppValidators.taxRate('-2'), isNotNull);
      expect(AppValidators.taxRate('150'), isNotNull);
      expect(AppValidators.taxRate('abc'), isNotNull);
    });
  });

  group('QA-03: Petty Cash, Reimbursement, Tax & Debt Business Logic', () {
    test('AccountModel distinguishes Petty Cash vs regular cash/bank', () {
      final petty = AccountModel.fromJson({
        'id': 'a1',
        'name': 'Kas Kecil Operasional',
        'type': 'kas',
        'account_number': 'PC-001',
        'is_petty_cash': true,
        'balance': 5000000,
      });
      final bank = AccountModel.fromJson({
        'id': 'a2',
        'name': 'BCA Giro',
        'type': 'bank',
        'is_petty_cash': false,
        'balance': 100000000,
      });

      expect(petty.isPettyCash, isTrue);
      expect(petty.displayType, 'Kas Kecil (Petty Cash)');
      expect(bank.isPettyCash, isFalse);
      expect(bank.displayType, 'Rekening Bank');
    });

    test('TransactionModel preserves PPN, PPh, FundingSource, and Resubmit count', () {
      final trx = TransactionModel.fromJson({
        'id': 't1',
        'transaction_code': 'TRX-20261215-001',
        'user_id': 'u1',
        'account_id': 'a1',
        'category_id': 'c1',
        'type': 'expense',
        'amount': 10900000,
        'base_amount': 10000000,
        'is_ppn': true,
        'ppn_rate': 11,
        'ppn_amount': 1100000,
        'is_pph': true,
        'pph_rate': 2,
        'pph_amount': 200000,
        'funding_source': 'reimbursement',
        'reimbursement_status': 'unpaid',
        'description': 'Jasa Konsultan',
        'status': 'rejected',
        'rejection_note': 'Nota buram',
        'resubmitted_count': 2,
        'created_at': '2026-12-15T08:00:00Z',
      });

      expect(trx.hasTax, isTrue);
      expect(trx.isReimbursement, isTrue);
      expect(trx.effectiveBaseAmount, 10000000);
      expect(trx.ppnAmount, 1100000);
      expect(trx.pphAmount, 200000);
      expect(trx.resubmittedCount, 2);
      expect(trx.status, TransactionStatus.rejected);
    });

    test('DebtModel parses createdBy and detects overdue, dueSoon, partial, paid', () {
      final now = DateTime.now();
      final overdue = DebtModel.fromJson({
        'id': 'd1',
        'type': 'utang',
        'party_name': 'CV A',
        'amount': 1000000,
        'paid_amount': 250000,
        'due_date': now.subtract(const Duration(days: 2)).toIso8601String(),
        'status': 'partial',
        'created_by': 'u-staf-1',
      });
      final dueSoon = DebtModel(
        id: 'd2',
        type: DebtType.piutang,
        partyName: 'PT B',
        amount: 2000000,
        dueDate: now.add(const Duration(days: 2)),
        status: DebtStatus.unpaid,
      );
      final paid = overdue.copyWith(status: DebtStatus.paid, paidAmount: 1000000);

      expect(overdue.createdBy, 'u-staf-1');
      expect(overdue.isOverdue, isTrue);
      expect(overdue.remainingAmount, 750000);
      expect(dueSoon.isDueSoon, isTrue);
      expect(dueSoon.isOverdue, isFalse);
      expect(paid.isOverdue, isFalse);
      expect(paid.remainingAmount, 0);
    });

    test('TaxSummaryReport handles PPN Lebih Bayar (negative ppnNet) safely', () {
      final lebihBayar = TaxSummaryReport(
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 31),
        ppnOutput: 500000,
        ppnInput: 900000,
        ppnNet: -400000,
        pphTotal: 150000,
        taxableIncomeCount: 1,
        taxableExpenseCount: 2,
      );
      expect(lebihBayar.totalTaxPayable, 150000);
    });
  });

  group('QA-04: Offline Sync Queue & Error Mapping', () {
    test('OfflineTransactionItem serializes and restores cleanly', () {
      final item = OfflineTransactionItem(
        localId: 'off_123456',
        userId: 'u1',
        userName: 'Andi',
        accountId: 'a1',
        accountName: 'Kas Kecil',
        categoryId: 'c1',
        categoryName: 'BBM',
        type: TransactionType.expense,
        amount: 111000,
        baseAmount: 100000,
        isPpn: true,
        ppnRate: 11,
        ppnAmount: 11000,
        isPph: false,
        pphRate: 2,
        pphAmount: 0,
        fundingSource: FundingSource.pettyCash,
        transactionDate: DateTime(2026, 12, 15),
        description: 'Isi BBM lapangan',
        createdAt: DateTime(2026, 12, 15, 9, 0),
      );

      final restored = OfflineTransactionItem.fromJson(item.toJson());
      expect(restored.localId, 'off_123456');
      expect(restored.fundingSource, FundingSource.pettyCash);
      expect(restored.ppnAmount, 11000);

      final display = restored.toDisplayTransaction();
      expect(display.isOfflinePending, isTrue);
      expect(display.id, 'off_123456');
    });

    test('AppErrorMapper maps network, RPC missing, & backend business errors safely', () {
      expect(
        AppErrorMapper.isNetworkError(const SocketException('No route')),
        isTrue,
      );
      expect(
        AppErrorMapper.toUserMessage(
          const PostgrestException(
            message: 'Transaksi di atas Rp 5.000.000 memerlukan persetujuan Manager.',
          ),
        ),
        contains('Rp 5.000.000'),
      );
      expect(
        AppErrorMapper.toUserMessage(
          const PostgrestException(message: 'not found', code: 'PGRST202'),
        ),
        contains('supabase_migration.sql'),
      );
      expect(
        AppErrorMapper.toUserMessage(
          const PostgrestException(message: 'permission denied', code: '42501'),
        ),
        contains('tidak memiliki izin'),
      );
    });
  });

  group('QA-05: UI Consistency & Audit Log Enhancements', () {
    testWidgets('SummaryMetricCard defaults to clean Manager layout (no pill bg)', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SummaryMetricCard(
              label: 'Rekening & Kas',
              subtitle: 'Kas, Bank, E-Wallet',
              value: '8',
              icon: Icons.account_balance_outlined,
              accentColor: Colors.indigo,
            ),
          ),
        ),
      );

      expect(find.text('Rekening & Kas'), findsOneWidget);
      expect(find.text('Kas, Bank, E-Wallet'), findsOneWidget);
      expect(find.text('8'), findsOneWidget);
    });

    testWidgets('TransactionTile renders Reimbursement, Tax, Resubmit & Offline tags', (
      WidgetTester tester,
    ) async {
      final trx = TransactionModel(
        id: 't1',
        userId: 'u1',
        accountId: 'a1',
        categoryId: 'c1',
        type: TransactionType.expense,
        amount: 555000,
        baseAmount: 500000,
        isPpn: true,
        ppnAmount: 55000,
        fundingSource: FundingSource.reimbursement,
        description: 'Konsumsi rapat klien',
        categoryName: 'Konsumsi',
        status: TransactionStatus.pending,
        resubmittedCount: 1,
        createdAt: DateTime(2026, 12, 15, 10, 0),
        isOfflinePending: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TransactionTile(transaction: trx),
          ),
        ),
      );

      expect(find.text('Konsumsi rapat klien'), findsOneWidget);
      expect(find.textContaining('Reimbursement'), findsOneWidget);
      expect(find.text('PPN'), findsOneWidget);
      expect(find.text('Revisi #1'), findsOneWidget);
      expect(find.text('Offline Sync'), findsOneWidget);
    });

    test('AuditLogModel formats all 6 modules and admin_password_reset clearly', () {
      final pwResetLog = AuditLogModel(
        id: 'l1',
        actorId: 'u-adm',
        actorName: 'Admin Sistem',
        action: 'UPDATE',
        targetTable: 'profiles',
        targetId: 'u-staf',
        details: const {'event': 'admin_password_reset'},
        createdAt: DateTime(2026, 12, 15),
      );
      expect(pwResetLog.tableLabel, 'Pengguna');
      expect(
        pwResetLog.readableSummary,
        'Admin mengganti kata sandi akun pengguna',
      );

      final accLog = AuditLogModel(
        id: 'l2',
        actorId: 'u-fin',
        action: 'UPDATE',
        targetTable: 'accounts',
        targetId: 'a1',
        details: const {
          'name': 'Kas Kecil',
          'old_balance': 5000000,
          'balance': 4500000,
        },
        createdAt: DateTime(2026, 12, 15),
      );
      expect(accLog.tableLabel, 'Rekening & Kas');
      expect(accLog.actionLabel, 'Perubahan/Approval');
      expect(accLog.readableSummary, contains('Kas Kecil'));
      expect(accLog.readableSummary, contains('→'));

      final insertLog = AuditLogModel(
        id: 'l3',
        actorId: 'u-fin',
        action: 'INSERT',
        targetTable: 'transactions',
        targetId: 't1',
        details: const {},
        createdAt: DateTime(2026, 12, 15),
      );
      expect(insertLog.actionLabel, 'Tambah Data');

      final deleteLog = AuditLogModel(
        id: 'l4',
        actorId: 'u-adm',
        action: 'DELETE',
        targetTable: 'categories',
        targetId: 'c1',
        details: const {},
        createdAt: DateTime(2026, 12, 15),
      );
      expect(deleteLog.actionLabel, 'Penghapusan Data');
    });

    testWidgets('AuditLogTile opens detail bottom sheet on tap', (
      WidgetTester tester,
    ) async {
      final log = AuditLogModel(
        id: 'l1',
        actorId: 'u1',
        actorName: 'Citra Manager',
        actorRole: 'manager',
        action: 'UPDATE',
        targetTable: 'transactions',
        targetId: '12345678-aaaa-bbbb-cccc-1234567890ab',
        details: const {
          'description': 'Pembelian kertas A4',
          'old_status': 'pending',
          'status': 'approved',
        },
        createdAt: DateTime(2026, 12, 15, 11, 0),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AuditLogTile(log: log),
          ),
        ),
      );

      expect(find.text('Perubahan/Approval'), findsOneWidget);
      expect(find.text('Transaksi'), findsOneWidget);
      expect(find.text('Citra Manager'), findsOneWidget);

      await tester.tap(find.byType(AuditLogTile));
      await tester.pumpAndSettle();

      expect(find.text('Detail Log • Transaksi'), findsOneWidget);
      expect(find.text('Rincian Perubahan'), findsOneWidget);
      expect(find.text('Perubahan/Approval'), findsNWidgets(2));
    });
  });

  group('QA-06: Splash Screen, Dynamic Chart & App Icon Assets', () {
    testWidgets('CompTingSplashView renders white background, unified CompTingLogo & retry', (
      WidgetTester tester,
    ) async {
      var retried = false;
      await tester.pumpWidget(
        const MaterialApp(home: CompTingSplashView()),
      );
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, AppColors.surface);
      expect(find.byType(CompTingLogo), findsOneWidget);
      expect(find.text('CompTing'), findsOneWidget);
      expect(find.text('Company Accounting Mobile'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: CompTingSplashView(
            errorMessage: 'Koneksi gagal',
            onRetry: () => retried = true,
          ),
        ),
      );
      expect(find.text('Koneksi gagal'), findsOneWidget);
      await tester.tap(find.text('Coba Lagi'));
      expect(retried, isTrue);
    });

    testWidgets('Smart Animate moves CompTingLogo upward from Splash to Login', (
      WidgetTester tester,
    ) async {
      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWith((ref) => null),
            authControllerProvider.overrideWith(
              (ref) => _FakeAuthController(),
            ),
          ],
          child: MaterialApp(
            navigatorKey: navKey,
            home: const CompTingSplashView(),
          ),
        ),
      );

      final splashLogoTop = tester.getTopLeft(find.byType(CompTingLogo)).dy;

      navKey.currentState!.pushReplacement<void, void>(
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 650),
          pageBuilder: (_, _, _) => const LoginPage(),
          transitionsBuilder: (_, anim, _, child) =>
              FadeTransition(opacity: anim, child: child),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      final loginLogoTop = tester.getTopLeft(find.byType(CompTingLogo)).dy;
      expect(find.text('Masuk ke Akun Anda'), findsOneWidget);
      expect(loginLogoTop, lessThan(splashLogoTop));
    });

    testWidgets('CashFlowChartCard displays dynamic custom period title', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CashFlowChartCard(
              title: 'Arus Kas (01 Des – 15 Des)',
              series: [
                CashFlowSeriesPoint(
                  label: '01 Des',
                  cashIn: 2000000,
                  cashOut: 500000,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Arus Kas (01 Des – 15 Des)'), findsOneWidget);
    });

    test('MasterDataTabIndexProvider switches cleanly across Admin sub-tabs', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(masterDataTabIndexProvider), 0);
      container.read(masterDataTabIndexProvider.notifier).state = 1;
      expect(container.read(masterDataTabIndexProvider), 1);
      container.read(masterDataTabIndexProvider.notifier).state = 2;
      expect(container.read(masterDataTabIndexProvider), 2);
    });

    test('Android & Web launcher icons and native splash assets exist', () {
      final requiredFiles = [
        'android/app/src/main/res/mipmap-mdpi/ic_launcher.png',
        'android/app/src/main/res/mipmap-hdpi/ic_launcher.png',
        'android/app/src/main/res/mipmap-xhdpi/ic_launcher.png',
        'android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png',
        'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
        'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml',
        'android/app/src/main/res/drawable/ic_launcher_foreground.xml',
        'android/app/src/main/res/drawable/splash_logo.xml',
        'android/app/src/main/res/drawable/launch_background.xml',
        'android/app/src/main/res/drawable-v21/launch_background.xml',
        'android/app/src/main/res/values/colors.xml',
        'android/app/src/main/res/values-v31/styles.xml',
        'android/app/src/main/res/values-night-v31/styles.xml',
        'web/favicon.png',
        'web/icons/Icon-192.png',
        'web/icons/Icon-512.png',
        'web/icons/Icon-maskable-192.png',
        'web/icons/Icon-maskable-512.png',
      ];

      for (final relPath in requiredFiles) {
        final file = File(relPath);
        expect(file.existsSync(), isTrue, reason: 'Missing asset: $relPath');
        expect(file.lengthSync(), greaterThan(0), reason: 'Empty asset: $relPath');
      }
    });
  });
}

class _FakeAuthController extends StateNotifier<AsyncValue<UserProfile?>>
    implements AuthController {
  _FakeAuthController() : super(const AsyncValue.data(null));

  @override
  Future<void> restoreSession() async {}

  @override
  Future<void> signIn({
    required String email,
    required String password,
    bool rememberMe = true,
  }) async {}

  @override
  Future<void> signOut() async {}
}
