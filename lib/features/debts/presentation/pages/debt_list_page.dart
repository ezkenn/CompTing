import 'dart:async';

import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/router/route_paths.dart';
import 'package:compting/core/utils/currency_formatter.dart';
import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/core/widgets/status_badge.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/debts/data/debt_repository.dart';
import 'package:compting/features/debts/domain/debt_model.dart';
import 'package:compting/features/debts/presentation/providers/debt_provider.dart';
import 'package:compting/features/debts/presentation/widgets/settle_debt_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class DebtListPage extends ConsumerStatefulWidget {
  const DebtListPage({super.key, this.standalone = false});

  final bool standalone;

  @override
  ConsumerState<DebtListPage> createState() => _DebtListPageState();
}

class _DebtListPageState extends ConsumerState<DebtListPage> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  Timer? _debounce;

  DebtTabFilter _activeTab = DebtTabFilter.piutang;
  String _statusFilter = 'active'; // 'active', 'overdue', 'paid', 'all'
  String _searchQuery = '';

  final List<DebtModel> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = ref.read(currentUserProvider);
      if (user?.role == UserRole.staf) {
        _activeTab = DebtTabFilter.reimbursement;
      }
      _load(reset: true);
    });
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
        _scrollController.position.maxScrollExtent - 200) {
      _load(reset: false);
    }
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      setState(() => _searchQuery = val.trim());
      _load(reset: true);
    });
  }

  Future<void> _load({required bool reset}) async {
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
      final res = await ref.read(debtRepositoryProvider).fetchDebtsPage(
            tabFilter: _activeTab,
            statusFilter: _statusFilter,
            searchQuery: _searchQuery,
            onlyForEmployee: user.role == UserRole.staf ? user : null,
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
    // Auto-refresh saat tagihan berubah dari tab Beranda / Approval
    ref.listen<AsyncValue<List<DebtModel>>>(
      debtsProvider,
      (prev, next) {
        if (prev != null && next.hasValue && !_loading) {
          _load(reset: true);
        }
      },
    );

    final user = ref.watch(currentUserProvider);
    final isStaf = user?.role == UserRole.staf;
    final canCreate =
        user?.role == UserRole.finance || user?.role == UserRole.staf;
    final canSettle =
        user?.role == UserRole.finance || user?.role == UserRole.manager;

    final totalRemaining = _items.fold<double>(
      0,
      (sum, d) => sum + (d.isPaid ? d.amount : d.remainingAmount),
    );

    final body = Column(
      children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            children: [
              TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  hintText: 'Cari nama pihak, no. invoice, atau catatan...',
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
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<DebtTabFilter>(
                  segments: [
                    if (!isStaf)
                      const ButtonSegment(
                        value: DebtTabFilter.piutang,
                        label: Text('Piutang'),
                      ),
                    const ButtonSegment(
                      value: DebtTabFilter.utang,
                      label: Text('Utang'),
                    ),
                    const ButtonSegment(
                      value: DebtTabFilter.reimbursement,
                      label: Text('Reimburse'),
                    ),
                  ],
                  selected: {_activeTab},
                  onSelectionChanged: (s) {
                    setState(() => _activeTab = s.first);
                    _load(reset: true);
                  },
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _StatusChip(
                      label: 'Belum Lunas',
                      selected: _statusFilter == 'active',
                      onTap: () {
                        setState(() => _statusFilter = 'active');
                        _load(reset: true);
                      },
                    ),
                    const SizedBox(width: 8),
                    _StatusChip(
                      label: 'Terlambat',
                      selected: _statusFilter == 'overdue',
                      onTap: () {
                        setState(() => _statusFilter = 'overdue');
                        _load(reset: true);
                      },
                    ),
                    const SizedBox(width: 8),
                    _StatusChip(
                      label: 'Sudah Lunas',
                      selected: _statusFilter == 'paid',
                      onTap: () {
                        setState(() => _statusFilter = 'paid');
                        _load(reset: true);
                      },
                    ),
                    const SizedBox(width: 8),
                    _StatusChip(
                      label: 'Semua',
                      selected: _statusFilter == 'all',
                      onTap: () {
                        setState(() => _statusFilter = 'all');
                        _load(reset: true);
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
              : _error != null && _items.isEmpty
                  ? ErrorRetryView(
                      message: _error!,
                      onRetry: () => _load(reset: true),
                    )
                  : RefreshIndicator(
                      onRefresh: () => _load(reset: true),
                      child: ListView(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 92),
                        children: [
                          // Ringkasan Bergaya Manager (Hero Dark Solid)
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.heroDark,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Total ${_activeTab.label} (${_statusFilter == 'paid' ? 'Lunas' : 'Sisa Tagihan'})',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.white70,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      CurrencyText(
                                        totalRemaining,
                                        style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${_items.length} item',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (_items.isEmpty)
                            EmptyStateView(
                              icon: Icons.request_quote_outlined,
                              title: 'Daftar Kosong',
                              subtitle:
                                  'Belum ada data ${_activeTab.label.toLowerCase()} pada filter ini.',
                            )
                          else ...[
                            ..._items.map(
                              (debt) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _DebtCard(
                                  debt: debt,
                                  onSettle: (!canSettle ||
                                          debt.isPaid ||
                                          debt.isPendingApproval)
                                      ? null
                                      : () async {
                                          await SettleDebtSheet.show(
                                            context,
                                            debt: debt,
                                          );
                                          if (mounted) _load(reset: true);
                                        },
                                ),
                              ),
                            ),
                            if (_loadingMore)
                              const Padding(
                                padding: EdgeInsets.all(14),
                                child: Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            else if (_hasMore)
                              Center(
                                child: TextButton(
                                  onPressed: () => _load(reset: false),
                                  child: const Text('Muat Lebih Banyak'),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
        ),
      ],
    );

    return Scaffold(
      appBar: widget.standalone
          ? AppBar(title: const Text('Utang, Piutang & Reimbursement'))
          : null,
      backgroundColor: AppColors.background,
      body: body,
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              heroTag: widget.standalone
                  ? 'fab_debt_list_standalone'
                  : 'fab_debt_list',
              onPressed: () async {
                final created = await context.push<bool>(RoutePaths.debtNew);
                if (created == true) _load(reset: true);
              },
              icon: const Icon(Icons.add_alert_outlined),
              label: Text(isStaf ? 'Ajukan Utang' : 'Tambah Tagihan'),
            )
          : null,
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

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
      onSelected: (_) => onTap(),
    );
  }
}

class _DebtCard extends StatelessWidget {
  const _DebtCard({
    required this.debt,
    this.onSettle,
  });

  final DebtModel debt;
  final VoidCallback? onSettle;

  @override
  Widget build(BuildContext context) {
    final progress =
        debt.amount > 0 ? (debt.paidAmount / debt.amount).clamp(0.0, 1.0) : 0.0;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      debt.partyName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    if ((debt.invoiceNumber ?? '').isNotEmpty)
                      Text(
                        'Inv: ${debt.invoiceNumber}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              StatusBadge.fromDebt(debt),
            ],
          ),
          if ((debt.notes ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              debt.notes!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (debt.paidAmount > 0 && !debt.isPaid) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: AppColors.border,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Terbayar ${CurrencyFormatter.format(debt.paidAmount)} dari ${CurrencyFormatter.format(debt.amount)}',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CurrencyText(
                      debt.isPaid ? debt.amount : debt.remainingAmount,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(
                          Icons.event_outlined,
                          size: 13.5,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${DateFormatter.shortDate(debt.dueDate)} • ${DateFormatter.dueRelative(debt.dueDate)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: debt.isOverdue
                                  ? AppColors.danger
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onSettle != null)
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    minimumSize: const Size(104, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: onSettle,
                  child: const Text('Bayar', style: TextStyle(fontSize: 13)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
