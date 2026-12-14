import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/router/route_paths.dart';
import 'package:compting/core/utils/currency_formatter.dart';
import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/core/widgets/offline_sync_banner.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/core/widgets/status_badge.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/dashboard/presentation/widgets/account_balance_carousel.dart';
import 'package:compting/features/dashboard/presentation/widgets/cashflow_chart_card.dart';
import 'package:compting/features/dashboard/presentation/widgets/summary_metric_card.dart';
import 'package:compting/features/debts/presentation/providers/debt_provider.dart';
import 'package:compting/features/reports/presentation/providers/report_provider.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class FinanceDashboardPage extends ConsumerWidget {
  const FinanceDashboardPage({
    super.key,
    required this.onSwitchTab,
  });

  final ValueChanged<int> onSwitchTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final accountsAsync = ref.watch(accountsProvider);
    final cashFlowAsync = ref.watch(cashFlowReportProvider);
    final profitLossAsync = ref.watch(profitLossReportProvider);
    final debtsAsync = ref.watch(debtsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(accountsProvider);
        ref.invalidate(cashFlowReportProvider);
        ref.invalidate(profitLossReportProvider);
        ref.invalidate(debtsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          const OfflineSyncBanner(),

          // Hero Card Total Kas & Bank (Desain Manager)
          accountsAsync.when(
            loading: () => const LoadingStateView(),
            error: (e, _) => ErrorRetryView(
              message: AppErrorMapper.toUserMessage(e),
              onRetry: () => ref.invalidate(accountsProvider),
            ),
            data: (accounts) {
              final totalBalance = accounts.fold<double>(
                0,
                (sum, a) => sum + a.balance,
              );
              final pettyCashTotal = accounts
                  .where((a) => a.isPettyCash)
                  .fold<double>(0, (s, a) => s + a.balance);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.heroDark,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Halo, ${user?.fullName ?? 'Finance'}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                            InkWell(
                              onTap: () => context.push(RoutePaths.masterData),
                              child: const Text(
                                'Kelola Kategori →',
                                style: TextStyle(
                                  color: AppColors.accent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Total Posisi Kas & Bank',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        CurrencyText(
                          totalBalance,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (pettyCashTotal > 0) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Termasuk Kas Kecil: ${CurrencyFormatter.format(pettyCashTotal)}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.accent,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(0, 46),
                                ),
                                onPressed: () =>
                                    context.push(RoutePaths.transactionNew),
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('Catat Transaksi'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.35),
                                ),
                                minimumSize: const Size(0, 46),
                              ),
                              onPressed: () =>
                                  context.push(RoutePaths.accountsLedger),
                              icon: const Icon(
                                Icons.account_balance_wallet_outlined,
                                size: 17,
                              ),
                              label: const Text('Mutasi'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Saldo Rekening & Kas Kecil',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () =>
                            context.push(RoutePaths.accountsLedger),
                        child: const Text('Mutasi'),
                      ),
                    ],
                  ),
                  AccountBalanceCarousel(
                    accounts: accounts,
                    onTapAccount: (acc) => context.push(
                      RoutePaths.accountsLedger,
                      extra: acc.id,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),

          // Ringkasan Laba Rugi 30 Hari
          profitLossAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
            data: (pl) => Row(
              children: [
                Expanded(
                  child: SummaryMetricCard(
                    label: 'Pendapatan (30 Hr)',
                    value: CurrencyFormatter.formatCompact(pl.totalIncome),
                    icon: Icons.trending_up_rounded,
                    accentColor: AppColors.success,
                    onTap: () => onSwitchTab(3),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SummaryMetricCard(
                    label: 'Pengeluaran (30 Hr)',
                    value: CurrencyFormatter.formatCompact(pl.totalExpense),
                    icon: Icons.trending_down_rounded,
                    accentColor: AppColors.danger,
                    onTap: () => onSwitchTab(3),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Reminder Jatuh Tempo & Reimbursement
          debtsAsync.maybeWhen(
            data: (debts) {
              final urgent = debts
                  .where((d) => !d.isPaid && (d.isOverdue || d.isDueSoon))
                  .toList()
                ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
              if (urgent.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Jatuh Tempo (${urgent.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => onSwitchTab(2),
                        child: const Text('Kelola'),
                      ),
                    ],
                  ),
                  ...urgent.take(3).map(
                    (debt) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AppCard(
                        onTap: () => onSwitchTab(2),
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Icon(
                              Icons.notifications_active_outlined,
                              size: 20,
                              color: debt.isOverdue
                                  ? AppColors.danger
                                  : AppColors.warning,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    debt.partyName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  Text(
                                    '${debt.isReimbursement ? 'Reimbursement' : debt.type.label} • ${DateFormatter.dueRelative(debt.dueDate)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                CurrencyText(
                                  debt.remainingAmount,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                StatusBadge.fromDebt(debt),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),

          // Grafik Arus Kas
          cashFlowAsync.when(
            loading: () => const LoadingStateView(),
            error: (e, _) => ErrorRetryView(
              message: AppErrorMapper.toUserMessage(e),
              onRetry: () => ref.invalidate(cashFlowReportProvider),
            ),
            data: (cf) => CashFlowChartCard(series: cf.series),
          ),
        ],
      ),
    );
  }
}
