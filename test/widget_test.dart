import 'package:compting/core/services/offline_sync_provider.dart';
import 'package:compting/core/services/offline_sync_service.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/status_badge.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/dashboard/presentation/widgets/cashflow_chart_card.dart';
import 'package:compting/features/debts/data/debt_repository.dart';
import 'package:compting/features/debts/domain/debt_model.dart';
import 'package:compting/features/reports/domain/financial_report_models.dart';
import 'package:compting/features/transactions/data/transaction_repository.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('UserRole parses all 4 roles including admin', () {
    expect(UserRole.fromString('staf'), UserRole.staf);
    expect(UserRole.fromString('finance'), UserRole.finance);
    expect(UserRole.fromString('manager'), UserRole.manager);
    expect(UserRole.fromString('admin'), UserRole.admin);
  });

  test('DebtModel calculates remainingAmount and partial status', () {
    final debt = DebtModel.fromJson({
      'id': 'd1',
      'type': 'utang',
      'party_name': 'CV Supplier',
      'amount': 1000000,
      'paid_amount': 400000,
      'due_date': '2027-01-01',
      'status': 'partial',
      'is_reimbursement': true,
    });
    expect(debt.remainingAmount, 600000);
    expect(debt.isPartial, true);
    expect(debt.isReimbursement, true);
  });

  test('TaxSummaryReport computes totalTaxPayable correctly', () {
    final report = TaxSummaryReport(
      startDate: DateTime(2026, 1, 1),
      endDate: DateTime(2026, 1, 31),
      ppnOutput: 1100000,
      ppnInput: 550000,
      ppnNet: 550000,
      pphTotal: 200000,
      taxableIncomeCount: 2,
      taxableExpenseCount: 1,
    );
    expect(report.totalTaxPayable, 750000);
  });

  testWidgets('StatusBadge renders clean transaction and offline states', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              StatusBadge.fromTransactionStatus(TransactionStatus.approved),
              StatusBadge.offlinePending(),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Disetujui'), findsOneWidget);
    expect(find.text('Offline Sync'), findsOneWidget);
  });

  test('TransactionRepository detects cost_centers 42501 permission error', () {
    const ccDenied = PostgrestException(
      message: 'permission denied for table cost_centers',
      code: '42501',
      details: 'Forbidden',
      hint: 'GRANT SELECT ON public.cost_centers TO authenticated;',
    );
    const trxDenied = PostgrestException(
      message: 'permission denied for table transactions',
      code: '42501',
    );
    expect(TransactionRepository.isCostCentersSelectError(ccDenied), isTrue);
    expect(TransactionRepository.isCostCentersSelectError(trxDenied), isFalse);
  });

  test('OfflineSyncState filters pending items and errors per user', () {
    final now = DateTime(2026, 5, 1);
    final financeItem = OfflineTransactionItem(
      localId: 'off_1',
      userId: 'finance-1',
      userName: 'Budi Finance',
      accountId: 'acc-1',
      accountName: 'Kas Utama',
      categoryId: 'cat-1',
      categoryName: 'Operasional',
      type: TransactionType.expense,
      amount: 100000,
      baseAmount: 100000,
      isPpn: false,
      ppnRate: 11,
      ppnAmount: 0,
      isPph: false,
      pphRate: 2,
      pphAmount: 0,
      fundingSource: FundingSource.companyCash,
      transactionDate: now,
      description: 'Beli ATK',
      createdAt: now,
      lastError: 'Server menolak transaksi',
    );
    final stafItem = OfflineTransactionItem(
      localId: 'off_2',
      userId: 'staf-1',
      userName: 'Andi Staf',
      accountId: 'acc-1',
      accountName: 'Kas Utama',
      categoryId: 'cat-1',
      categoryName: 'Operasional',
      type: TransactionType.expense,
      amount: 50000,
      baseAmount: 50000,
      isPpn: false,
      ppnRate: 11,
      ppnAmount: 0,
      isPph: false,
      pphRate: 2,
      pphAmount: 0,
      fundingSource: FundingSource.pettyCash,
      transactionDate: now,
      description: 'Parkir',
      createdAt: now,
    );

    final state = OfflineSyncState(queue: [financeItem, stafItem]);
    expect(state.pendingCountForUser('finance-1'), 1);
    expect(state.pendingCountForUser('staf-1'), 1);
    expect(state.pendingCountForUser('manager-1'), 0);
    expect(state.firstSyncErrorForUser('finance-1'), 'Server menolak transaksi');
    expect(state.firstSyncErrorForUser('staf-1'), isNull);
  });

  testWidgets('AppCard with CheckboxListTile and SwitchListTile has no Material warning', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CheckboxListTile(
                  value: true,
                  onChanged: (_) {},
                  title: const Text('PPN'),
                ),
                SwitchListTile(
                  value: false,
                  onChanged: (_) {},
                  title: const Text('Reminder'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('PPN'), findsOneWidget);
    expect(find.text('Reminder'), findsOneWidget);
  });

  test('DebtRepository auto-requires Manager approval for Finance paying Utang > Rp 5.000.000', () {
    const finance = UserProfile(
      id: 'fin-1',
      fullName: 'Budi Finance',
      email: 'fin@test.id',
      role: UserRole.finance,
    );
    const manager = UserProfile(
      id: 'mgr-1',
      fullName: 'Citra Manager',
      email: 'mgr@test.id',
      role: UserRole.manager,
    );
    final utang = DebtModel.fromJson({
      'id': 'u1',
      'type': 'utang',
      'party_name': 'CV Supplier Besar',
      'amount': 10000000,
      'paid_amount': 0,
      'due_date': '2027-01-01',
      'status': 'unpaid',
    });
    final piutang = DebtModel.fromJson({
      'id': 'p1',
      'type': 'piutang',
      'party_name': 'PT Customer',
      'amount': 10000000,
      'paid_amount': 0,
      'due_date': '2027-01-01',
      'status': 'unpaid',
    });

    expect(
      DebtRepository.requiresManagerApproval(
        debt: utang,
        actor: finance,
        paymentAmount: 5000001,
      ),
      isTrue,
    );
    expect(
      DebtRepository.requiresManagerApproval(
        debt: utang,
        actor: finance,
        paymentAmount: 5000000,
      ),
      isFalse,
    );
    expect(
      DebtRepository.requiresManagerApproval(
        debt: piutang,
        actor: finance,
        paymentAmount: 9000000,
      ),
      isFalse,
    );
    expect(
      DebtRepository.requiresManagerApproval(
        debt: utang,
        actor: manager,
        paymentAmount: 9000000,
      ),
      isFalse,
    );
  });

  test('CashFlowChartCard computes clean per-10jt Y-axis scale without decimal top label', () {
    final scale43m = CashFlowChartCard.computeAxisScale(43400000);
    expect(scale43m.interval, 10000000);
    expect(scale43m.maxY, 50000000);

    final scale22m = CashFlowChartCard.computeAxisScale(22200000);
    expect(scale22m.interval, 10000000);
    expect(scale22m.maxY, 30000000);

    final scale5m = CashFlowChartCard.computeAxisScale(5000000);
    expect(scale5m.interval, 1000000);
    expect(scale5m.maxY, 5000000);
  });
}
