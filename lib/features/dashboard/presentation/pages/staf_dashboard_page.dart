import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/router/route_paths.dart';
import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/core/widgets/offline_sync_banner.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/core/widgets/status_badge.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/dashboard/presentation/widgets/summary_metric_card.dart';
import 'package:compting/features/debts/presentation/providers/debt_provider.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:compting/features/transactions/presentation/widgets/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class StafDashboardPage extends ConsumerWidget {
  const StafDashboardPage({super.key, required this.onSwitchTab});

  final ValueChanged<int> onSwitchTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final transactionsAsync = ref.watch(transactionsProvider);
    final debtsAsync = ref.watch(debtsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(transactionsProvider);
        ref.invalidate(debtsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          const OfflineSyncBanner(),

          // Hero Card Staf — Mengikuti gaya solid bersih halaman Manager
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.heroDark,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Halo, ${user?.fullName ?? 'Staf'}',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Catat Transaksi Lapangan',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Lampirkan foto nota fisik. Tetap dapat dipakai meski sinyal minim (Offline-First).',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 46),
                  ),
                  onPressed: () => context.push(RoutePaths.transactionNew),
                  icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                  label: const Text('Catat Transaksi + Foto Nota'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Ringkasan Status Pengajuan
          transactionsAsync.when(
            loading: () => const LoadingStateView(),
            error: (e, _) => ErrorRetryView(
              message: AppErrorMapper.toUserMessage(e),
              onRetry: () => ref.invalidate(transactionsProvider),
            ),
            data: (items) {
              final pendingCount = items
                  .where((t) => t.status == TransactionStatus.pending)
                  .length;
              final approvedCount = items
                  .where((t) => t.status == TransactionStatus.approved)
                  .length;
              final rejectedList = items
                  .where((t) => t.status == TransactionStatus.rejected)
                  .toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SummaryMetricCard(
                          label: 'Pending',
                          value: '$pendingCount',
                          icon: Icons.schedule_rounded,
                          accentColor: AppColors.warning,
                          onTap: () => onSwitchTab(1),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SummaryMetricCard(
                          label: 'Disetujui',
                          value: '$approvedCount',
                          icon: Icons.verified_outlined,
                          accentColor: AppColors.success,
                          onTap: () => onSwitchTab(1),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SummaryMetricCard(
                          label: 'Ditolak',
                          value: '${rejectedList.length}',
                          icon: Icons.cancel_outlined,
                          accentColor: AppColors.danger,
                          onTap: () => onSwitchTab(1),
                        ),
                      ),
                    ],
                  ),

                  // Banner cepat Resubmit jika ada transaksi ditolak
                  if (rejectedList.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    AppCard(
                      borderColor: AppColors.danger.withValues(alpha: 0.4),
                      padding: const EdgeInsets.all(14),
                      onTap: () => context.push(
                        RoutePaths.transactionEdit,
                        extra: rejectedList.first,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.edit_note_rounded,
                            color: AppColors.danger,
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${rejectedList.length} Transaksi Perlu Revisi',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  'Ketuk untuk mengedit & mengajukan ulang tanpa mengetik dari nol.',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),

                  // Pengingat Reimbursement / Tagihan Milik Staf
                  debtsAsync.maybeWhen(
                    data: (debts) {
                      final upcoming = debts
                          .where(
                            (d) =>
                                !d.isPaid &&
                                (d.employeeId == user?.id ||
                                    d.createdBy == user?.id),
                          )
                          .toList()
                        ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
                      if (upcoming.isEmpty) return const SizedBox.shrink();
                      final nearest = upcoming.first;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Tagihan & Reimburse Terdekat',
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
                                onPressed: () => onSwitchTab(2),
                                child: const Text('Lihat Semua'),
                              ),
                            ],
                          ),
                          AppCard(
                            onTap: () => onSwitchTab(2),
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.notifications_active_outlined,
                                  color: AppColors.warning,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        nearest.partyName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${nearest.isReimbursement ? 'Reimbursement' : nearest.type.label} • ${DateFormatter.dueRelative(nearest.dueDate)}',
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
                                      nearest.remainingAmount,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    StatusBadge.fromDebt(nearest),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                        ],
                      );
                    },
                    orElse: () => const SizedBox.shrink(),
                  ),

                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Pengajuan Terbaru Anda',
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
                        onPressed: () => onSwitchTab(1),
                        child: const Text('Riwayat'),
                      ),
                    ],
                  ),
                  if (items.isEmpty)
                    const EmptyStateView(
                      icon: Icons.receipt_long_outlined,
                      title: 'Belum Ada Transaksi',
                      subtitle:
                          'Mulai catat pemasukan atau pengeluaran harian Anda.',
                    )
                  else
                    ...items.take(5).map(
                          (trx) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: TransactionTile(
                              transaction: trx,
                              onTap: () => context.push(
                                RoutePaths.transactionDetail,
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
