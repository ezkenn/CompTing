import 'dart:async';

import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/router/route_paths.dart';
import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/core/widgets/status_badge.dart';
import 'package:compting/features/approvals/presentation/providers/approval_provider.dart';
import 'package:compting/features/debts/domain/debt_model.dart';
import 'package:compting/features/debts/presentation/providers/debt_provider.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:compting/features/transactions/presentation/widgets/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class ApprovalQueuePage extends ConsumerStatefulWidget {
  const ApprovalQueuePage({super.key});

  @override
  ConsumerState<ApprovalQueuePage> createState() => _ApprovalQueuePageState();
}

class _ApprovalQueuePageState extends ConsumerState<ApprovalQueuePage> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  String _searchQuery = '';
  TransactionType? _typeFilter;
  FundingSource? _fundingFilter;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _searchQuery = val.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final pendingDebtsAsync = ref.watch(pendingDebtApprovalsProvider);
    final debtCount = pendingDebtsAsync.valueOrNull?.length ?? 0;

    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: 'Cari deskripsi atau kode pengajuan...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChip(
                        label: _typeFilter?.label ?? 'Tipe: Semua',
                        selected: _typeFilter != null,
                        onSelected: () {
                          setState(() {
                            _typeFilter = _typeFilter == null
                                ? TransactionType.expense
                                : _typeFilter == TransactionType.expense
                                    ? TransactionType.income
                                    : null;
                          });
                        },
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label: _fundingFilter == null
                            ? 'Dana: Semua'
                            : _fundingFilter == FundingSource.reimbursement
                                ? 'Reimburse'
                                : _fundingFilter == FundingSource.pettyCash
                                    ? 'Kas Kecil'
                                    : 'Kas Perusahaan',
                        selected: _fundingFilter != null,
                        onSelected: () {
                          setState(() {
                            final vals = FundingSource.values;
                            final next = _fundingFilter == null
                                ? 0
                                : vals.indexOf(_fundingFilter!) + 1;
                            _fundingFilter =
                                next >= vals.length ? null : vals[next];
                          });
                        },
                      ),
                    ],
                  ),
                ),
                TabBar(
                  labelColor: AppColors.primary,
                  unselectedLabelColor: AppColors.textSecondary,
                  indicatorColor: AppColors.primary,
                  tabs: [
                    const Tab(text: 'Pending'),
                    Tab(text: debtCount > 0 ? 'Utang ($debtCount)' : 'Utang'),
                    const Tab(text: 'Riwayat'),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: TabBarView(
              children: [
                _PaginatedApprovalTab(
                  key: ValueKey('pending-$_searchQuery-$_typeFilter-$_fundingFilter'),
                  pendingOnly: true,
                  searchQuery: _searchQuery,
                  typeFilter: _typeFilter,
                  fundingFilter: _fundingFilter,
                  emptyTitle: 'Tidak Ada Antrean Pending',
                  emptySubtitle:
                      'Semua pengajuan transaksi sudah Anda tinjau.',
                ),
                _DebtApprovalTab(
                  debtsAsync: pendingDebtsAsync,
                  onRefresh: () async =>
                      ref.invalidate(pendingDebtApprovalsProvider),
                ),
                _PaginatedApprovalTab(
                  key: ValueKey('history-$_searchQuery-$_typeFilter-$_fundingFilter'),
                  pendingOnly: false,
                  searchQuery: _searchQuery,
                  typeFilter: _typeFilter,
                  fundingFilter: _fundingFilter,
                  emptyTitle: 'Belum Ada Riwayat Keputusan',
                  emptySubtitle:
                      'Transaksi yang disetujui atau ditolak akan tampil di sini.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PaginatedApprovalTab extends ConsumerStatefulWidget {
  const _PaginatedApprovalTab({
    super.key,
    required this.pendingOnly,
    required this.searchQuery,
    required this.typeFilter,
    required this.fundingFilter,
    required this.emptyTitle,
    required this.emptySubtitle,
  });

  final bool pendingOnly;
  final String searchQuery;
  final TransactionType? typeFilter;
  final FundingSource? fundingFilter;
  final String emptyTitle;
  final String emptySubtitle;

  @override
  ConsumerState<_PaginatedApprovalTab> createState() =>
      _PaginatedApprovalTabState();
}

class _PaginatedApprovalTabState extends ConsumerState<_PaginatedApprovalTab> {
  final _scrollController = ScrollController();
  final List<TransactionModel> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(reset: true));
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_hasMore || _loadingMore || _loading) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _load(reset: false);
    }
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _page = 0;
        _hasMore = true;
      });
    } else {
      setState(() => _loadingMore = true);
    }

    try {
      final res =
          await ref.read(approvalRepositoryProvider).fetchApprovalPage(
                pendingOnly: widget.pendingOnly,
                searchQuery: widget.searchQuery,
                typeFilter: widget.typeFilter,
                fundingSourceFilter: widget.fundingFilter,
                page: reset ? 0 : _page,
              );
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(res.items);
        _hasMore = res.hasMore;
        _page = res.page + 1;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppErrorMapper.toUserMessage(e);
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Auto-refresh saat antrean approval berubah dari Beranda Manager
    ref.listen<AsyncValue<List<TransactionModel>>>(
      approvalTransactionsProvider,
      (prev, next) {
        if (prev != null && next.hasValue && !_loading) {
          _load(reset: true);
        }
      },
    );

    if (_loading) return const LoadingStateView();
    if (_error != null && _items.isEmpty) {
      return ErrorRetryView(
        message: _error!,
        onRetry: () => _load(reset: true),
      );
    }
    if (_items.isEmpty) {
      return EmptyStateView(
        icon: Icons.fact_check_outlined,
        title: widget.emptyTitle,
        subtitle: widget.emptySubtitle,
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(approvalTransactionsProvider);
        await _load(reset: true);
      },
      child: ListView.separated(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        itemCount: _items.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index == _items.length) {
            if (_loadingMore) {
              return const Padding(
                padding: EdgeInsets.all(14),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              );
            }
            if (_hasMore) {
              return Center(
                child: TextButton(
                  onPressed: () => _load(reset: false),
                  child: const Text('Muat Lebih Banyak'),
                ),
              );
            }
            return const SizedBox.shrink();
          }

          final trx = _items[index];
          return TransactionTile(
            transaction: trx,
            showSubmitter: true,
            onTap: () async {
              await context.push(RoutePaths.approvalDetail, extra: trx);
              if (mounted) _load(reset: true);
            },
          );
        },
      ),
    );
  }
}

class _DebtApprovalTab extends ConsumerWidget {
  const _DebtApprovalTab({
    required this.debtsAsync,
    required this.onRefresh,
  });

  final AsyncValue<List<DebtModel>> debtsAsync;
  final Future<void> Function() onRefresh;

  Future<void> _decide(
    BuildContext context,
    WidgetRef ref,
    DebtModel debt,
    bool approve,
  ) async {
    final ok = await ref
        .read(debtActionProvider.notifier)
        .decidePaymentApproval(debtId: debt.id, approve: approve);
    if (!context.mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approve
                ? 'Pembayaran utang disetujui & saldo kas diperbarui.'
                : 'Pengajuan pembayaran utang ditolak.',
          ),
          backgroundColor: approve ? AppColors.success : AppColors.warning,
        ),
      );
    } else {
      final err = ref.read(debtActionProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err != null
                ? AppErrorMapper.toUserMessage(err)
                : 'Gagal memproses keputusan.',
          ),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actionState = ref.watch(debtActionProvider);
    return debtsAsync.when(
      loading: () => const LoadingStateView(),
      error: (e, _) => ErrorRetryView(
        message: AppErrorMapper.toUserMessage(e),
        onRetry: onRefresh,
      ),
      data: (items) {
        if (items.isEmpty) {
          return const EmptyStateView(
            icon: Icons.request_quote_outlined,
            title: 'Tidak Ada Pengajuan Bayar Utang',
            subtitle:
                'Pengajuan pembayaran utang vendor atau reimbursement dari Finance akan muncul di sini.',
          );
        }
        return RefreshIndicator(
          onRefresh: onRefresh,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final debt = items[index];
              final payAmount =
                  debt.requestedPaymentAmount ?? debt.remainingAmount;
              return AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            debt.partyName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        StatusBadge.fromDebt(debt),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Jatuh Tempo: ${DateFormatter.shortDate(debt.dueDate)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Nominal Bayar Diajukan',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        CurrencyText(
                          payAmount,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.danger,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.danger,
                              side: const BorderSide(color: AppColors.danger),
                              minimumSize: const Size(0, 42),
                            ),
                            onPressed: actionState.isLoading
                                ? null
                                : () => _decide(context, ref, debt, false),
                            child: const Text('Tolak'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.accent,
                              minimumSize: const Size(0, 42),
                            ),
                            onPressed: actionState.isLoading
                                ? null
                                : () => _decide(context, ref, debt, true),
                            child: const Text('Setujui Bayar'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: selected ? Colors.white : AppColors.textSecondary,
        ),
      ),
      selected: selected,
      selectedColor: AppColors.heroDark,
      backgroundColor: AppColors.surface,
      side: BorderSide(
        color: selected ? AppColors.heroDark : AppColors.borderStrong,
      ),
      showCheckmark: false,
      onSelected: (_) => onSelected(),
    );
  }
}
