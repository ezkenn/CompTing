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
import 'package:compting/features/approvals/presentation/providers/approval_provider.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/dashboard/presentation/widgets/account_balance_carousel.dart';
import 'package:compting/features/dashboard/presentation/widgets/cashflow_chart_card.dart';
import 'package:compting/features/dashboard/presentation/widgets/summary_metric_card.dart';
import 'package:compting/features/debts/presentation/providers/debt_provider.dart';
import 'package:compting/features/reports/presentation/providers/report_provider.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:compting/features/transactions/presentation/widgets/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class ManagerDashboardPage extends ConsumerWidget {
  const ManagerDashboardPage({
    super.key,
    required this.onSwitchTab,
  });

  final ValueChanged<int> onSwitchTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final approvalsAsync = ref.watch(approvalTransactionsProvider);
    final accountsAsync = ref.watch(accountsProvider);
    final cashFlowAsync = ref.watch(cashFlowReportProvider);
    final debtsAsync = ref.watch(debtsProvider);
    final pendingDebtApprovals =
        ref.watch(pendingDebtApprovalsProvider).valueOrNull ?? const [];

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(approvalTransactionsProvider);
        ref.invalidate(accountsProvider);
        ref.invalidate(cashFlowReportProvider);
        ref.invalidate(debtsProvider);
        ref.invalidate(pendingDebtApprovalsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          const OfflineSyncBanner(),
          approvalsAsync.when(
            loading: () => const LoadingStateView(),
            error: (e, _) => ErrorRetryView(
              message: AppErrorMapper.toUserMessage(e),
              onRetry: () => ref.invalidate(approvalTransactionsProvider),
            ),
            data: (items) {
              final pending = items
                  .where((t) => t.status == TransactionStatus.pending)
                  .toList();
              final approved = items
                  .where((t) => t.status == TransactionStatus.approved)
                  .length;
              final rejected = items
                  .where((t) => t.status == TransactionStatus.rejected)
                  .length;

              final totalPendingAll =
                  pending.length + pendingDebtApprovals.length;

              final accounts = accountsAsync.valueOrNull ?? const [];
              final totalBalance = accounts.fold<double>(
                0,
                (sum, a) => sum + a.balance,
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Hero Card (Desain Manager Asli + Ringkasan Kas Real-Time)
                  Container(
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
                              'Halo, ${user?.fullName ?? 'Manager'}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                            if (accounts.isNotEmpty)
                              InkWell(
                                onTap: () =>
                                    context.push(RoutePaths.accountsLedger),
                                child: const Text(
                                  'Mutasi Kas →',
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
                        Text(
                          '$totalPendingAll Pengajuan Menunggu Persetujuan',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            height: 1.3,
                          ),
                        ),
                        if (accounts.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          const Divider(color: Colors.white12, height: 1),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Total Kas & Bank',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                              CurrencyText(
                                totalBalance,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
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
                                onPressed: () => onSwitchTab(1),
                                icon: const Icon(
                                  Icons.fact_check_outlined,
                                  size: 18,
                                ),
                                label: const Text('Tinjau Approval'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.3),
                                ),
                                minimumSize: const Size(0, 46),
                              ),
                              onPressed: () => onSwitchTab(2),
                              icon: const Icon(
                                Icons.analytics_outlined,
                                size: 17,
                              ),
                              label: const Text('Laporan'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Expanded(
                        child: SummaryMetricCard(
                          label: 'Sudah Disetujui',
                          value: '$approved',
                          icon: Icons.verified_outlined,
                          accentColor: AppColors.success,
                          onTap: () => onSwitchTab(1),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SummaryMetricCard(
                          label: 'Ditolak (Revisi)',
                          value: '$rejected',
                          icon: Icons.cancel_outlined,
                          accentColor: AppColors.danger,
                          onTap: () => onSwitchTab(1),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Ringkasan Arus Kas 30 Hari
                  cashFlowAsync.maybeWhen(
                    data: (cf) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SummaryMetricCard(
                                label: 'Kas Masuk (30 Hr)',
                                value: CurrencyFormatter.formatCompact(
                                  cf.totalCashIn,
                                ),
                                icon: Icons.trending_up_rounded,
                                accentColor: AppColors.success,
                                onTap: () => onSwitchTab(2),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: SummaryMetricCard(
                                label: 'Kas Keluar (30 Hr)',
                                value: CurrencyFormatter.formatCompact(
                                  cf.totalCashOut,
                                ),
                                icon: Icons.trending_down_rounded,
                                accentColor: AppColors.danger,
                                onTap: () => onSwitchTab(2),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (cf.accounts.isNotEmpty) ...[
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Posisi Kas & Bank',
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
                                child: const Text('Lihat Mutasi'),
                              ),
                            ],
                          ),
                          AccountBalanceCarousel(
                            accounts: cf.accounts,
                            onTapAccount: (acc) => context.push(
                              RoutePaths.accountsLedger,
                              extra: acc.id,
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        CashFlowChartCard(series: cf.series),
                        const SizedBox(height: 16),
                      ],
                    ),
                    orElse: () => const SizedBox.shrink(),
                  ),

                  // Reminder Utang & Piutang Jatuh Tempo
                  debtsAsync.maybeWhen(
                    data: (debts) {
                      final alerts = debts
                          .where((d) => !d.isPaid && (d.isOverdue || d.isDueSoon))
                          .toList()
                        ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
                      if (alerts.isEmpty) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Reminder Jatuh Tempo (${alerts.length})',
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
                                onPressed: () => context.push(RoutePaths.debts),
                                child: const Text('Lihat Semua'),
                              ),
                            ],
                          ),
                          ...alerts.take(3).map(
                            (debt) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: AppCard(
                                onTap: () => context.push(RoutePaths.debts),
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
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
                          const SizedBox(height: 10),
                        ],
                      );
                    },
                    orElse: () => const SizedBox.shrink(),
                  ),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Antrean Prioritas',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextButton(
                        onPressed: () => onSwitchTab(1),
                        child: const Text('Buka Semua'),
                      ),
                    ],
                  ),
                  if (pending.isEmpty)
                    const EmptyStateView(
                      icon: Icons.done_all_rounded,
                      title: 'Semua Pengajuan Sudah Diproses',
                      subtitle:
                          'Tidak ada transaksi pending yang menunggu persetujuan saat ini.',
                    )
                  else
                    ...pending.take(4).map(
                          (trx) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: TransactionTile(
                              transaction: trx,
                              onTap: () => context.push(
                                RoutePaths.approvalDetail,
                                extra: trx,
                              ),
                            ),
                          ),
                        ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
