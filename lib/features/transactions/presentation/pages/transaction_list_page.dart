import 'dart:async';

import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/router/route_paths.dart';
import 'package:compting/core/services/offline_sync_provider.dart';
import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/offline_sync_banner.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/reports/data/spreadsheet_export_service.dart';
import 'package:compting/features/transactions/data/transaction_repository.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:compting/features/transactions/presentation/widgets/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class TransactionListPage extends ConsumerStatefulWidget {
  const TransactionListPage({super.key});

  @override
  ConsumerState<TransactionListPage> createState() =>
      _TransactionListPageState();
}

class _TransactionListPageState extends ConsumerState<TransactionListPage> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  Timer? _debounce;

  TransactionFilter _filter = const TransactionFilter();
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPage(reset: true));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_hasMore || _loadingMore || _loading) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 220) {
      _loadPage(reset: false);
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      setState(() {
        _filter = _filter.copyWith(searchQuery: value.trim());
      });
      _loadPage(reset: true);
    });
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: _filter.startDate != null && _filter.endDate != null
          ? DateTimeRange(start: _filter.startDate!, end: _filter.endDate!)
          : DateTimeRange(
              start: now.subtract(const Duration(days: 30)),
              end: now,
            ),
      firstDate: DateTime(2023),
      lastDate: now.add(const Duration(days: 1)),
    );
    if (picked != null) {
      setState(() {
        _filter = _filter.copyWith(
          startDate: () => picked.start,
          endDate: () => picked.end,
        );
      });
      await _loadPage(reset: true);
    }
  }

  Future<void> _loadPage({required bool reset}) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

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
      final result =
          await ref.read(transactionRepositoryProvider).fetchTransactionsPage(
                currentUser: user,
                filter: _filter,
                page: reset ? 0 : _page,
              );
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(result.items);
        _hasMore = result.hasMore;
        _page = result.page + 1;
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

  Future<void> _exportList(bool asExcel) async {
    if (_items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak ada data transaksi untuk diekspor.')),
      );
      return;
    }
    try {
      final result = await SpreadsheetExportService.exportTransactions(
        transactions: _items,
        asExcel: asExcel,
      );
      if (!mounted) return;
      await SpreadsheetExportService.showExportSuccessDialog(context, result);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppErrorMapper.toUserMessage(e)),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Auto-refresh saat transaksi berubah dari tab Beranda / Detail
    ref.listen<AsyncValue<List<TransactionModel>>>(
      transactionsProvider,
      (prev, next) {
        if (prev != null && next.hasValue && !_loading) {
          _loadPage(reset: true);
        }
      },
    );

    final user = ref.watch(currentUserProvider);
    final offlineQueue = ref
        .watch(offlineSyncProvider)
        .queue
        .where((e) => e.userId == user?.id)
        .map((e) => e.toDisplayTransaction())
        .where((t) {
          if (_filter.type != null && t.type != _filter.type) return false;
          if (_filter.fundingSource != null &&
              t.fundingSource != _filter.fundingSource) {
            return false;
          }
          if (_filter.status != null &&
              _filter.status != TransactionStatus.pending) {
            return false;
          }
          if (_filter.searchQuery.isNotEmpty &&
              !t.description
                  .toLowerCase()
                  .contains(_filter.searchQuery.toLowerCase())) {
            return false;
          }
          return true;
        })
        .toList();

    final displayItems = [...offlineQueue, ..._items];
    final canCreate =
        user?.role == UserRole.staf || user?.role == UserRole.finance;
    final canExport =
        user?.role == UserRole.finance || user?.role == UserRole.manager;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: _onSearchChanged,
                        decoration: InputDecoration(
                          hintText: 'Cari deskripsi atau kode transaksi...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    _onSearchChanged('');
                                  },
                                )
                              : null,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 11),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Filter Tanggal',
                      style: IconButton.styleFrom(
                        side: BorderSide(
                          color: _filter.startDate != null
                              ? AppColors.heroDark
                              : AppColors.borderStrong,
                        ),
                        backgroundColor: _filter.startDate != null
                            ? AppColors.heroDark
                            : AppColors.surface,
                        foregroundColor: _filter.startDate != null
                            ? Colors.white
                            : AppColors.textSecondary,
                      ),
                      onPressed: _filter.startDate != null
                          ? () {
                              setState(() {
                                _filter = _filter.copyWith(
                                  startDate: () => null,
                                  endDate: () => null,
                                );
                              });
                              _loadPage(reset: true);
                            }
                          : _pickDateRange,
                      icon: Icon(
                        _filter.startDate != null
                            ? Icons.event_busy_outlined
                            : Icons.date_range_outlined,
                        size: 20,
                      ),
                    ),
                    if (canExport) ...[
                      const SizedBox(width: 6),
                      PopupMenuButton<bool>(
                        tooltip: 'Ekspor Transaksi',
                        onSelected: _exportList,
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: true,
                            child: Text('Ekspor Excel (.xlsx)'),
                          ),
                          PopupMenuItem(
                            value: false,
                            child: Text('Ekspor CSV (.csv)'),
                          ),
                        ],
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.borderStrong),
                          ),
                          child: const Icon(
                            Icons.download_outlined,
                            size: 20,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (_filter.startDate != null && _filter.endDate != null) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Periode: ${DateFormatter.shortDate(_filter.startDate!)} – ${DateFormatter.shortDate(_filter.endDate!)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _CleanChip(
                        label: 'Semua',
                        selected: _filter.status == null,
                        onSelected: () {
                          setState(() {
                            _filter = _filter.copyWith(status: () => null);
                          });
                          _loadPage(reset: true);
                        },
                      ),
                      const SizedBox(width: 8),
                      ...TransactionStatus.values.map(
                        (status) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _CleanChip(
                            label: status.label,
                            selected: _filter.status == status,
                            onSelected: () {
                              setState(() {
                                _filter = _filter.copyWith(
                                  status: () => status,
                                );
                              });
                              _loadPage(reset: true);
                            },
                          ),
                        ),
                      ),
                      _CleanChip(
                        label: _filter.type?.label ?? 'Tipe: Semua',
                        selected: _filter.type != null,
                        onSelected: () {
                          setState(() {
                            final next = _filter.type == null
                                ? TransactionType.expense
                                : _filter.type == TransactionType.expense
                                    ? TransactionType.income
                                    : null;
                            _filter = _filter.copyWith(type: () => next);
                          });
                          _loadPage(reset: true);
                        },
                      ),
                      const SizedBox(width: 8),
                      _CleanChip(
                        label: _filter.fundingSource == null
                            ? 'Dana: Semua'
                            : _filter.fundingSource == FundingSource.pettyCash
                                ? 'Kas Kecil'
                                : _filter.fundingSource ==
                                        FundingSource.reimbursement
                                    ? 'Reimburse'
                                    : 'Kas Perusahaan',
                        selected: _filter.fundingSource != null,
                        onSelected: () {
                          setState(() {
                            final values = FundingSource.values;
                            final nextIdx = _filter.fundingSource == null
                                ? 0
                                : values.indexOf(_filter.fundingSource!) + 1;
                            final next =
                                nextIdx >= values.length ? null : values[nextIdx];
                            _filter =
                                _filter.copyWith(fundingSource: () => next);
                          });
                          _loadPage(reset: true);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const LoadingStateView()
                : _error != null && displayItems.isEmpty
                    ? ErrorRetryView(
                        message: _error!,
                        onRetry: () => _loadPage(reset: true),
                      )
                    : RefreshIndicator(
                        onRefresh: () async {
                          await ref
                              .read(offlineSyncProvider.notifier)
                              .syncPending();
                          await _loadPage(reset: true);
                        },
                        child: displayItems.isEmpty
                            ? ListView(
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                                    child: OfflineSyncBanner(),
                                  ),
                                  EmptyStateView(
                                    icon: Icons.receipt_long_outlined,
                                    title: 'Tidak Ada Transaksi Cocok',
                                    subtitle:
                                        'Ubah filter pencarian atau catat transaksi baru.',
                                    actionLabel:
                                        canCreate ? 'Catat Transaksi' : null,
                                    onAction: canCreate
                                        ? () async {
                                            final created =
                                                await context.push<bool>(
                                              RoutePaths.transactionNew,
                                            );
                                            if (created == true) {
                                              _loadPage(reset: true);
                                            }
                                          }
                                        : null,
                                  ),
                                ],
                              )
                            : ListView.separated(
                                controller: _scrollController,
                                padding:
                                    const EdgeInsets.fromLTRB(16, 12, 16, 92),
                                itemCount: displayItems.length + 2,
                                separatorBuilder: (_, idx) =>
                                    SizedBox(height: idx == 0 ? 4 : 10),
                                itemBuilder: (context, index) {
                                  if (index == 0) {
                                    return const OfflineSyncBanner();
                                  }
                                  if (index == displayItems.length + 1) {
                                    if (_loadingMore) {
                                      return const Padding(
                                        padding: EdgeInsets.all(16),
                                        child: Center(
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      );
                                    }
                                    if (_hasMore) {
                                      return Center(
                                        child: TextButton(
                                          onPressed: () =>
                                              _loadPage(reset: false),
                                          child: const Text(
                                            'Muat Lebih Banyak',
                                          ),
                                        ),
                                      );
                                    }
                                    return const Padding(
                                      padding: EdgeInsets.only(top: 6),
                                      child: Center(
                                        child: Text(
                                          'Semua data sudah ditampilkan',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    );
                                  }

                                  final trx = displayItems[index - 1];
                                  return TransactionTile(
                                    transaction: trx,
                                    showSubmitter:
                                        user?.role != UserRole.staf,
                                    onTap: () async {
                                      final changed = await context.push<bool>(
                                        RoutePaths.transactionDetail,
                                        extra: trx,
                                      );
                                      if (changed == true) {
                                        _loadPage(reset: true);
                                      }
                                    },
                                  );
                                },
                              ),
                      ),
          ),
        ],
      ),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              heroTag: 'fab_transaction_list',
              onPressed: () async {
                final created = await context.push<bool>(
                  RoutePaths.transactionNew,
                );
                if (created == true) {
                  _loadPage(reset: true);
                }
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Catat Transaksi'),
            )
          : null,
    );
  }
}

class _CleanChip extends StatelessWidget {
  const _CleanChip({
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
