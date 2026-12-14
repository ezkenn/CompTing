import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/features/reports/domain/financial_report_models.dart';
import 'package:compting/features/reports/presentation/providers/report_provider.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Halaman Kas & Bank serta Mutasi Buku Besar (Ledger Entries) berpaginasi.
class AccountLedgerPage extends ConsumerStatefulWidget {
  const AccountLedgerPage({
    super.key,
    this.initialAccountId,
  });

  final String? initialAccountId;

  @override
  ConsumerState<AccountLedgerPage> createState() => _AccountLedgerPageState();
}

class _AccountLedgerPageState extends ConsumerState<AccountLedgerPage> {
  final _scrollController = ScrollController();

  String? _selectedAccountId;
  String? _entryTypeFilter; // null, 'credit', 'debit'
  final List<LedgerEntryModel> _entries = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedAccountId = widget.initialAccountId;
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
          await ref.read(reportRepositoryProvider).fetchAccountLedgerPage(
                accountId: _selectedAccountId,
                entryType: _entryTypeFilter,
                page: reset ? 0 : _page,
              );
      if (!mounted) return;
      setState(() {
        if (reset) _entries.clear();
        _entries.addAll(res.items);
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
    final accountsAsync = ref.watch(accountsProvider);
    final accounts = accountsAsync.valueOrNull ?? const [];
    final selectedAcc = _selectedAccountId != null
        ? accounts.where((a) => a.id == _selectedAccountId).firstOrNull
        : null;
    final totalBalance = selectedAcc != null
        ? selectedAcc.balance
        : accounts.fold<double>(0, (s, a) => s + a.balance);

    return Scaffold(
      appBar: AppBar(title: const Text('Kas, Bank & Mutasi Ledger')),
      body: Column(
        children: [
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.heroDark,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        selectedAcc != null
                            ? '${selectedAcc.name} (${selectedAcc.displayType})'
                            : 'Total Seluruh Akun Kas & Bank',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 4),
                      CurrencyText(
                        totalBalance,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _LedgerChip(
                        label: 'Semua Akun',
                        selected: _selectedAccountId == null,
                        onTap: () {
                          setState(() => _selectedAccountId = null);
                          _load(reset: true);
                        },
                      ),
                      const SizedBox(width: 8),
                      ...accounts.map(
                        (a) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _LedgerChip(
                            label: a.isPettyCash ? '${a.name} (Kecil)' : a.name,
                            selected: _selectedAccountId == a.id,
                            onTap: () {
                              setState(() => _selectedAccountId = a.id);
                              _load(reset: true);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _LedgerChip(
                      label: 'Semua Mutasi',
                      selected: _entryTypeFilter == null,
                      onTap: () {
                        setState(() => _entryTypeFilter = null);
                        _load(reset: true);
                      },
                    ),
                    const SizedBox(width: 8),
                    _LedgerChip(
                      label: 'Uang Masuk',
                      selected: _entryTypeFilter == 'credit',
                      onTap: () {
                        setState(() => _entryTypeFilter = 'credit');
                        _load(reset: true);
                      },
                    ),
                    const SizedBox(width: 8),
                    _LedgerChip(
                      label: 'Uang Keluar',
                      selected: _entryTypeFilter == 'debit',
                      onTap: () {
                        setState(() => _entryTypeFilter = 'debit');
                        _load(reset: true);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const LoadingStateView()
                : _error != null && _entries.isEmpty
                    ? ErrorRetryView(
                        message: _error!,
                        onRetry: () => _load(reset: true),
                      )
                    : _entries.isEmpty
                        ? const EmptyStateView(
                            icon: Icons.account_balance_wallet_outlined,
                            title: 'Belum Ada Mutasi Ledger',
                            subtitle:
                                'Mutasi otomatis tercipta saat transaksi disetujui.',
                          )
                        : RefreshIndicator(
                            onRefresh: () async {
                              ref.invalidate(accountsProvider);
                              await _load(reset: true);
                            },
                            child: ListView.separated(
                              controller: _scrollController,
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                              itemCount: _entries.length + 1,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, index) {
                                if (index == _entries.length) {
                                  if (_loadingMore) {
                                    return const Padding(
                                      padding: EdgeInsets.all(14),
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
                                        onPressed: () => _load(reset: false),
                                        child: const Text('Muat Lebih Banyak'),
                                      ),
                                    );
                                  }
                                  return const SizedBox.shrink();
                                }

                                final item = _entries[index];
                                final color = item.isCredit
                                    ? AppColors.success
                                    : AppColors.danger;

                                return AppCard(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.transactionDescription ??
                                                  'Mutasi Otomatis',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              [
                                                if (item.accountName != null)
                                                  item.accountName!,
                                                if (item.transactionCode != null)
                                                  item.transactionCode!,
                                              ].join(' • '),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.textSecondary,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              DateFormatter.dateTime(
                                                item.recordedAt,
                                              ),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: AppColors.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          CurrencyText(
                                            item.isCredit
                                                ? item.amount
                                                : -item.amount,
                                            showSign: true,
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                              color: color,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          const Text(
                                            'Saldo Akhir',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              color: AppColors.textMuted,
                                            ),
                                          ),
                                          CurrencyText(
                                            item.balanceAfter,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

class _LedgerChip extends StatelessWidget {
  const _LedgerChip({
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
