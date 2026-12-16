import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/utils/currency_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/app_text_field.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/core/widgets/status_badge.dart';
import 'package:compting/features/admin/presentation/providers/admin_provider.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/transactions/domain/account_model.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:compting/features/transactions/domain/cost_center_model.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MasterDataPage extends ConsumerStatefulWidget {
  const MasterDataPage({super.key, this.standalone = false});

  final bool standalone;

  @override
  ConsumerState<MasterDataPage> createState() => _MasterDataPageState();
}

class _MasterDataPageState extends ConsumerState<MasterDataPage>
    with SingleTickerProviderStateMixin {
  String _search = '';
  TabController? _tabController;
  int _lastTabCount = 0;

  void _ensureTabController(int count, int desiredIndex) {
    if (_tabController == null || _lastTabCount != count) {
      _tabController?.dispose();
      _lastTabCount = count;
      final safeInitial = desiredIndex.clamp(0, count - 1);
      _tabController = TabController(
        length: count,
        vsync: this,
        initialIndex: safeInitial,
      );
      _tabController!.addListener(() {
        if (!_tabController!.indexIsChanging && mounted) {
          ref.read(masterDataTabIndexProvider.notifier).state =
              _tabController!.index;
        }
      });
    } else {
      final safeDesired = desiredIndex.clamp(0, count - 1);
      if (_tabController!.index != safeDesired) {
        _tabController!.animateTo(safeDesired);
      }
    }
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final desiredIndex = ref.watch(masterDataTabIndexProvider);
    final isAdmin = user?.role == UserRole.admin;

    final tabs = <Tab>[
      if (isAdmin) const Tab(text: 'Rekening & Kas'),
      const Tab(text: 'Kategori'),
      const Tab(text: 'Cost Center'),
    ];

    final views = <Widget>[
      if (isAdmin) _AccountsTab(search: _search),
      _CategoriesTab(search: _search),
      _CostCentersTab(search: _search),
    ];

    _ensureTabController(tabs.length, desiredIndex);

    final content = Column(
      children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Column(
            children: [
              TextField(
                onChanged: (v) => setState(() => _search = v.trim()),
                decoration: const InputDecoration(
                  hintText: 'Cari data master...',
                  prefixIcon: Icon(Icons.search_rounded, size: 20),
                  contentPadding: EdgeInsets.symmetric(vertical: 10),
                ),
              ),
              TabBar(
                controller: _tabController,
                labelColor: AppColors.primary,
                unselectedLabelColor: AppColors.textSecondary,
                indicatorColor: AppColors.primary,
                tabs: tabs,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: views,
          ),
        ),
      ],
    );

    if (widget.standalone) {
      return Scaffold(
        appBar: AppBar(
          title: Text(isAdmin ? 'Master Data' : 'Kategori & Cost Center'),
        ),
        body: content,
      );
    }

    return content;
  }
}

class _AccountsTab extends ConsumerWidget {
  const _AccountsTab({required this.search});

  final String search;

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref, {
    AccountModel? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final numCtrl = TextEditingController(text: existing?.accountNumber ?? '');
    final balCtrl = TextEditingController(
      text: existing != null
          ? CurrencyFormatter.format(existing.balance)
              .replaceFirst('Rp ', '')
              .trim()
          : '0',
    );
    var type = existing?.type ?? AccountType.kas;
    var isPettyCash = existing?.isPettyCash ?? false;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              20 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  existing == null
                      ? 'Tambah Rekening & Kas'
                      : 'Edit Rekening & Kas',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Nama Rekening / Kas',
                  controller: nameCtrl,
                  hintText: 'Contoh: Kas Kecil Operasional / BCA Giro',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<AccountType>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Tipe Akun'),
                  items: AccountType.values
                      .map(
                        (t) => DropdownMenuItem(value: t, child: Text(t.label)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => type = v);
                  },
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: 'Nomor Rekening / E-Wallet (Opsional)',
                  controller: numCtrl,
                  isRequired: false,
                  hintText: 'Contoh: 1234567890',
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: 'Saldo Saat Ini (Rp)',
                  controller: balCtrl,
                  prefixText: 'Rp ',
                  keyboardType: TextInputType.number,
                  inputFormatters: [RupiahInputFormatter()],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: AppColors.accent,
                  title: const Text(
                    'Tandai sebagai Kas Kecil (Petty Cash)',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  value: isPettyCash,
                  onChanged: (v) => setModalState(() => isPettyCash = v),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (existing != null) ...[
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                            side: const BorderSide(color: AppColors.danger),
                          ),
                          onPressed: () async {
                            final ok = await ref
                                .read(adminActionProvider.notifier)
                                .deleteAccount(existing.id);
                            if (ctx.mounted) Navigator.of(ctx).pop(ok);
                          },
                          child: const Text('Hapus'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.heroDark,
                        ),
                        onPressed: () async {
                          if (nameCtrl.text.trim().isEmpty) return;
                          final ok = await ref
                              .read(adminActionProvider.notifier)
                              .saveAccount(
                                id: existing?.id,
                                name: nameCtrl.text,
                                type: type,
                                accountNumber: numCtrl.text,
                                isPettyCash: isPettyCash,
                                balance: CurrencyFormatter.parse(balCtrl.text),
                              );
                          if (ctx.mounted) Navigator.of(ctx).pop(ok);
                        },
                        child: const Text('Simpan Rekening'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Data Rekening & Kas berhasil diperbarui.'),
          backgroundColor: AppColors.success,
        ),
      );
    } else if (saved == false && context.mounted) {
      final err = ref.read(adminActionProvider).error;
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppErrorMapper.toUserMessage(err)),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(accountsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: accountsAsync.when(
        loading: () => const LoadingStateView(),
        error: (e, _) => ErrorRetryView(
          message: AppErrorMapper.toUserMessage(e),
          onRetry: () => ref.invalidate(accountsProvider),
        ),
        data: (items) {
          final filtered = search.isEmpty
              ? items
              : items
                  .where(
                    (a) => a.name.toLowerCase().contains(search.toLowerCase()),
                  )
                  .toList();
          if (filtered.isEmpty) {
            return const EmptyStateView(
              icon: Icons.account_balance_outlined,
              title: 'Belum Ada Akun Kas & Bank',
              subtitle: 'Tambahkan akun kas tunai, kas kecil, bank, atau e-wallet.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 84),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, idx) {
              final acc = filtered[idx];
              return AppCard(
                onTap: () => _openForm(context, ref, existing: acc),
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            acc.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              acc.displayType,
                              if ((acc.accountNumber ?? '').isNotEmpty)
                                acc.accountNumber!,
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    CurrencyText(
                      acc.balance,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.edit_outlined,
                      size: 17,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_master_accounts',
        onPressed: () => _openForm(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah Rekening/Kas'),
      ),
    );
  }
}

class _CategoriesTab extends ConsumerWidget {
  const _CategoriesTab({required this.search});

  final String search;

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref, {
    CategoryModel? existing,
  }) async {
    final costCenters = ref.read(costCentersProvider).valueOrNull ?? const [];
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final ccCtrl = TextEditingController(text: existing?.costCenter ?? 'Umum');
    var type = existing?.type ?? TransactionType.expense;
    String? selectedCcId = existing?.costCenterId;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              20 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  existing == null
                      ? 'Tambah Kategori Transaksi'
                      : 'Edit Kategori Transaksi',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Nama Kategori',
                  controller: nameCtrl,
                  hintText: 'Contoh: Biaya Operasional / Penjualan Produk',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<TransactionType>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Tipe Transaksi'),
                  items: TransactionType.values
                      .map(
                        (t) => DropdownMenuItem(value: t, child: Text(t.label)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => type = v);
                  },
                ),
                const SizedBox(height: 12),
                if (costCenters.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: costCenters.any((c) => c.id == selectedCcId)
                        ? selectedCcId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Cost Center Default',
                    ),
                    items: costCenters
                        .map(
                          (cc) => DropdownMenuItem(
                            value: cc.id,
                            child: Text(cc.displayLabel),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      setModalState(() {
                        selectedCcId = v;
                        final found =
                            costCenters.where((c) => c.id == v).firstOrNull;
                        if (found != null) ccCtrl.text = found.name;
                      });
                    },
                  )
                else
                  AppTextField(
                    label: 'Cost Center Default',
                    controller: ccCtrl,
                  ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (existing != null) ...[
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                            side: const BorderSide(color: AppColors.danger),
                          ),
                          onPressed: () async {
                            final ok = await ref
                                .read(adminActionProvider.notifier)
                                .deleteCategory(existing.id);
                            if (ctx.mounted) Navigator.of(ctx).pop(ok);
                          },
                          child: const Text('Hapus'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.heroDark,
                        ),
                        onPressed: () async {
                          if (nameCtrl.text.trim().isEmpty) return;
                          final ok = await ref
                              .read(adminActionProvider.notifier)
                              .saveCategory(
                                id: existing?.id,
                                name: nameCtrl.text,
                                type: type,
                                costCenter: ccCtrl.text,
                                costCenterId: selectedCcId,
                              );
                          if (ctx.mounted) Navigator.of(ctx).pop(ok);
                        },
                        child: const Text('Simpan Kategori'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kategori berhasil diperbarui.'),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(categoriesProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: categoriesAsync.when(
        loading: () => const LoadingStateView(),
        error: (e, _) => ErrorRetryView(
          message: AppErrorMapper.toUserMessage(e),
          onRetry: () => ref.invalidate(categoriesProvider),
        ),
        data: (items) {
          final filtered = search.isEmpty
              ? items
              : items
                  .where(
                    (c) =>
                        c.name.toLowerCase().contains(search.toLowerCase()) ||
                        c.costCenter
                            .toLowerCase()
                            .contains(search.toLowerCase()),
                  )
                  .toList();
          if (filtered.isEmpty) {
            return const EmptyStateView(
              icon: Icons.category_outlined,
              title: 'Belum Ada Kategori',
              subtitle: 'Tambahkan kategori pemasukan atau pengeluaran.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 84),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, idx) {
              final cat = filtered[idx];
              return AppCard(
                onTap: () => _openForm(context, ref, existing: cat),
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cat.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Cost Center: ${cat.costCenter}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: cat.type.label,
                      foregroundColor: cat.type == TransactionType.income
                          ? AppColors.success
                          : AppColors.danger,
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_master_categories',
        onPressed: () => _openForm(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah Kategori'),
      ),
    );
  }
}

class _CostCentersTab extends ConsumerWidget {
  const _CostCentersTab({required this.search});

  final String search;

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref, {
    CostCenterModel? existing,
  }) async {
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            20 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                existing == null ? 'Tambah Cost Center' : 'Edit Cost Center',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              AppTextField(
                label: 'Kode (Singkat)',
                controller: codeCtrl,
                hintText: 'Contoh: OPS / MKT / PRJ-A',
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Nama Cost Center',
                controller: nameCtrl,
                hintText: 'Contoh: Operasional Pusat',
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Deskripsi (Opsional)',
                controller: descCtrl,
                isRequired: false,
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (existing != null && !existing.id.startsWith('default-')) ...[
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          side: const BorderSide(color: AppColors.danger),
                        ),
                        onPressed: () async {
                          final ok = await ref
                              .read(adminActionProvider.notifier)
                              .deleteCostCenter(existing.id);
                          if (ctx.mounted) Navigator.of(ctx).pop(ok);
                        },
                        child: const Text('Hapus'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.heroDark,
                      ),
                      onPressed: () async {
                        if (codeCtrl.text.trim().isEmpty ||
                            nameCtrl.text.trim().isEmpty) {
                          return;
                        }
                        final ok = await ref
                            .read(adminActionProvider.notifier)
                            .saveCostCenter(
                              id: existing?.id.startsWith('default-') == true
                                  ? null
                                  : existing?.id,
                              code: codeCtrl.text,
                              name: nameCtrl.text,
                              description: descCtrl.text,
                            );
                        if (ctx.mounted) Navigator.of(ctx).pop(ok);
                      },
                      child: const Text('Simpan Cost Center'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cost Center berhasil diperbarui.'),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ccAsync = ref.watch(costCentersProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ccAsync.when(
        loading: () => const LoadingStateView(),
        error: (e, _) => ErrorRetryView(
          message: AppErrorMapper.toUserMessage(e),
          onRetry: () => ref.invalidate(costCentersProvider),
        ),
        data: (items) {
          final filtered = search.isEmpty
              ? items
              : items
                  .where(
                    (c) =>
                        c.name.toLowerCase().contains(search.toLowerCase()) ||
                        c.code.toLowerCase().contains(search.toLowerCase()),
                  )
                  .toList();
          if (filtered.isEmpty) {
            return const EmptyStateView(
              icon: Icons.workspaces_outlined,
              title: 'Belum Ada Cost Center',
              subtitle: 'Tambahkan divisi atau proyek untuk pemisahan laporan.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 84),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, idx) {
              final cc = filtered[idx];
              return AppCard(
                onTap: () => _openForm(context, ref, existing: cc),
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cc.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          if ((cc.description ?? '').isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              cc.description!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: cc.code,
                      foregroundColor: AppColors.primary,
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_master_cost_centers',
        onPressed: () => _openForm(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah Cost Center'),
      ),
    );
  }
}
