import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/router/route_paths.dart';
import 'package:compting/core/utils/currency_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/features/admin/presentation/providers/admin_provider.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/dashboard/presentation/widgets/summary_metric_card.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:compting/features/transactions/presentation/widgets/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class AdminDashboardPage extends ConsumerWidget {
  const AdminDashboardPage({
    super.key,
    required this.onSwitchTab,
  });

  final ValueChanged<int> onSwitchTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final accountsAsync = ref.watch(accountsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final costCentersAsync = ref.watch(costCentersProvider);
    final transactionsAsync = ref.watch(transactionsProvider);

    final accounts = accountsAsync.valueOrNull ?? const [];
    final categories = categoriesAsync.valueOrNull ?? const [];
    final costCenters = costCentersAsync.valueOrNull ?? const [];
    final totalBalance = accounts.fold<double>(0, (s, a) => s + a.balance);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(accountsProvider);
        ref.invalidate(categoriesProvider);
        ref.invalidate(costCentersProvider);
        ref.invalidate(transactionsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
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
                  'Halo, ${user?.fullName ?? 'Admin'}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Administrasi Sistem & Master Data',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Total saldo terdaftar: ${CurrencyFormatter.format(totalBalance)}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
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
                        icon: const Icon(Icons.group_outlined, size: 18),
                        label: const Text('Kelola Pengguna'),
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
                      onPressed: () => onSwitchTab(2),
                      icon: const Icon(Icons.tune_rounded, size: 17),
                      label: const Text('Master Data'),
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
                  label: 'Rekening & Kas',
                  subtitle: 'Kas, Bank, E-Wallet',
                  value: '${accounts.length}',
                  icon: Icons.account_balance_outlined,
                  accentColor: AppColors.primary,
                  onTap: () {
                    ref.read(masterDataTabIndexProvider.notifier).state = 0;
                    onSwitchTab(2);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SummaryMetricCard(
                  label: 'Kategori Transaksi',
                  subtitle: 'Masuk & Keluar',
                  value: '${categories.length}',
                  icon: Icons.category_outlined,
                  accentColor: AppColors.accent,
                  onTap: () {
                    ref.read(masterDataTabIndexProvider.notifier).state = 1;
                    onSwitchTab(2);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SummaryMetricCard(
            label: 'Cost Center',
            subtitle: 'Divisi & Proyek',
            value: '${costCenters.length}',
            icon: Icons.workspaces_outlined,
            accentColor: AppColors.info,
            onTap: () {
              ref.read(masterDataTabIndexProvider.notifier).state = 2;
              onSwitchTab(2);
            },
          ),
          const SizedBox(height: 20),

          const Text(
            'Aktivitas Transaksi Terbaru (Read-Only)',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          transactionsAsync.when(
            loading: () => const LoadingStateView(),
            error: (e, _) => ErrorRetryView(
              message: AppErrorMapper.toUserMessage(e),
              onRetry: () => ref.invalidate(transactionsProvider),
            ),
            data: (items) {
              if (items.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.receipt_long_outlined,
                  title: 'Belum Ada Transaksi',
                  subtitle: 'Transaksi operasional perusahaan akan tampil di sini.',
                );
              }
              return Column(
                children: items
                    .take(5)
                    .map(
                      (trx) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TransactionTile(
                          transaction: trx,
                          showSubmitter: true,
                          onTap: () => context.push(
                            RoutePaths.transactionDetail,
                            extra: trx,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}
