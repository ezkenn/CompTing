import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/services/offline_sync_provider.dart';
import 'package:compting/core/widgets/compting_logo.dart';
import 'package:compting/features/admin/presentation/pages/admin_dashboard_page.dart';
import 'package:compting/features/admin/presentation/pages/admin_users_page.dart';
import 'package:compting/features/admin/presentation/pages/master_data_page.dart';
import 'package:compting/features/approvals/presentation/pages/approval_queue_page.dart';
import 'package:compting/features/approvals/presentation/providers/approval_provider.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/auth/presentation/widgets/profile_sheet.dart';
import 'package:compting/features/dashboard/presentation/pages/finance_dashboard_page.dart';
import 'package:compting/features/dashboard/presentation/pages/manager_dashboard_page.dart';
import 'package:compting/features/dashboard/presentation/pages/staf_dashboard_page.dart';
import 'package:compting/features/debts/presentation/pages/debt_list_page.dart';
import 'package:compting/features/reports/presentation/pages/reports_hub_page.dart';
import 'package:compting/features/reports/presentation/widgets/audit_log_viewer.dart';
import 'package:compting/features/transactions/presentation/pages/transaction_list_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Kerangka navigasi bawah dinamis sesuai 4 peran pada spesifikasi:
/// - Staf: Beranda, Transaksi, Utang/Reimburse
/// - Finance: Beranda, Transaksi, Utang/Piutang, Laporan
/// - Manager: Beranda, Approval, Laporan
/// - Admin: Beranda, Pengguna, Master Data
class RoleShellPage extends ConsumerStatefulWidget {
  const RoleShellPage({super.key});

  @override
  ConsumerState<RoleShellPage> createState() => _RoleShellPageState();
}

class _RoleShellPageState extends ConsumerState<RoleShellPage> {
  int _currentIndex = 0;

  void _setTab(int index) {
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final syncState = ref.watch(offlineSyncProvider);
    final userPendingSyncCount = syncState.pendingCountForUser(user.id);
    final pendingCount = user.role == UserRole.manager
        ? ref.watch(pendingApprovalsCountProvider)
        : 0;

    final tabs = _tabsForRole(user.role, pendingCount);
    final safeIndex = _currentIndex.clamp(0, tabs.length - 1);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const CompTingLogo(size: 32, borderRadius: 8),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tabs[safeIndex].title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    'CompTing • ${user.role.label}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (!syncState.isOnline || userPendingSyncCount > 0)
            IconButton(
              tooltip: 'Status Sinkronisasi Offline',
              onPressed: () async {
                final synced = await ref
                    .read(offlineSyncProvider.notifier)
                    .syncPending();
                if (!context.mounted) return;
                if (userPendingSyncCount == 0 && synced == 0) return;
                final latestErr = ref
                    .read(offlineSyncProvider)
                    .firstSyncErrorForUser(user.id);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      synced > 0
                          ? '$synced transaksi offline berhasil disinkronkan!'
                          : latestErr ??
                              'Belum dapat menyinkronkan. Periksa koneksi internet.',
                    ),
                    backgroundColor: synced > 0
                        ? AppColors.success
                        : latestErr != null
                            ? AppColors.danger
                            : AppColors.warning,
                  ),
                );
              },
              icon: Badge(
                isLabelVisible: userPendingSyncCount > 0,
                label: Text('$userPendingSyncCount'),
                child: Icon(
                  syncState.isOnline
                      ? Icons.cloud_upload_outlined
                      : Icons.cloud_off_rounded,
                  color: syncState.isOnline
                      ? AppColors.info
                      : AppColors.warning,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              tooltip: 'Profil & Ganti Akun',
              style: IconButton.styleFrom(
                side: const BorderSide(color: AppColors.border),
                foregroundColor: AppColors.textPrimary,
              ),
              onPressed: () => ProfileSheet.show(context),
              icon: const Icon(Icons.person_outline_rounded, size: 20),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: safeIndex,
        children: tabs.map((t) => t.page).toList(),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: _setTab,
        destinations: tabs.map((t) => t.destination).toList(),
      ),
    );
  }

  List<_RoleTab> _tabsForRole(UserRole role, int pendingCount) {
    switch (role) {
      case UserRole.staf:
        return [
          _RoleTab(
            title: 'Beranda Staf',
            page: StafDashboardPage(onSwitchTab: _setTab),
            destination: const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Beranda',
            ),
          ),
          const _RoleTab(
            title: 'Transaksi Lapangan',
            page: TransactionListPage(),
            destination: NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: 'Transaksi',
            ),
          ),
          const _RoleTab(
            title: 'Utang & Reimburse',
            page: DebtListPage(),
            destination: NavigationDestination(
              icon: Icon(Icons.request_quote_outlined),
              selectedIcon: Icon(Icons.request_quote_rounded),
              label: 'Tagihan',
            ),
          ),
        ];

      case UserRole.finance:
        return [
          _RoleTab(
            title: 'Beranda Finance',
            page: FinanceDashboardPage(onSwitchTab: _setTab),
            destination: const NavigationDestination(
              icon: Icon(Icons.account_balance_outlined),
              selectedIcon: Icon(Icons.account_balance_rounded),
              label: 'Beranda',
            ),
          ),
          const _RoleTab(
            title: 'Transaksi',
            page: TransactionListPage(),
            destination: NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: 'Transaksi',
            ),
          ),
          const _RoleTab(
            title: 'Utang & Piutang',
            page: DebtListPage(),
            destination: NavigationDestination(
              icon: Icon(Icons.request_quote_outlined),
              selectedIcon: Icon(Icons.request_quote_rounded),
              label: 'Tagihan',
            ),
          ),
          const _RoleTab(
            title: 'Laporan & Pajak',
            page: ReportsHubPage(),
            destination: NavigationDestination(
              icon: Icon(Icons.analytics_outlined),
              selectedIcon: Icon(Icons.analytics_rounded),
              label: 'Laporan',
            ),
          ),
        ];

      case UserRole.manager:
        return [
          _RoleTab(
            title: 'Beranda Manager',
            page: ManagerDashboardPage(onSwitchTab: _setTab),
            destination: const NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard_rounded),
              label: 'Beranda',
            ),
          ),
          _RoleTab(
            title: 'Antrean Approval',
            page: const ApprovalQueuePage(),
            destination: NavigationDestination(
              icon: Badge(
                isLabelVisible: pendingCount > 0,
                label: Text('$pendingCount'),
                child: const Icon(Icons.fact_check_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: pendingCount > 0,
                label: Text('$pendingCount'),
                child: const Icon(Icons.fact_check_rounded),
              ),
              label: 'Approval',
            ),
          ),
          const _RoleTab(
            title: 'Laporan Keuangan',
            page: ReportsHubPage(),
            destination: NavigationDestination(
              icon: Icon(Icons.analytics_outlined),
              selectedIcon: Icon(Icons.analytics_rounded),
              label: 'Laporan',
            ),
          ),
        ];

      case UserRole.admin:
        return [
          _RoleTab(
            title: 'Beranda Admin',
            page: AdminDashboardPage(onSwitchTab: _setTab),
            destination: const NavigationDestination(
              icon: Icon(Icons.admin_panel_settings_outlined),
              selectedIcon: Icon(Icons.admin_panel_settings_rounded),
              label: 'Beranda',
            ),
          ),
          const _RoleTab(
            title: 'Manajemen Pengguna',
            page: AdminUsersPage(),
            destination: NavigationDestination(
              icon: Icon(Icons.group_outlined),
              selectedIcon: Icon(Icons.group_rounded),
              label: 'Pengguna',
            ),
          ),
          const _RoleTab(
            title: 'Master Data',
            page: MasterDataPage(),
            destination: NavigationDestination(
              icon: Icon(Icons.tune_rounded),
              selectedIcon: Icon(Icons.tune_rounded),
              label: 'Master Data',
            ),
          ),
          const _RoleTab(
            title: 'Log Aktivitas',
            page: AuditLogViewer(),
            destination: NavigationDestination(
              icon: Icon(Icons.history_outlined),
              selectedIcon: Icon(Icons.history_rounded),
              label: 'Log',
            ),
          ),
        ];
    }
  }
}

class _RoleTab {
  const _RoleTab({
    required this.title,
    required this.page,
    required this.destination,
  });

  final String title;
  final Widget page;
  final NavigationDestination destination;
}
