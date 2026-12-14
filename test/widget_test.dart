import 'package:compting/core/widgets/status_badge.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/debts/domain/debt_model.dart';
import 'package:compting/features/reports/domain/financial_report_models.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
