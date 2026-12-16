import 'dart:io';

import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/utils/currency_formatter.dart';
import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/utils/validators.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/app_text_field.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/core/widgets/receipt_viewer_page.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/features/transactions/domain/account_model.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:compting/features/transactions/domain/cost_center_model.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:compting/features/transactions/presentation/widgets/receipt_picker_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class TransactionFormPage extends ConsumerStatefulWidget {
  const TransactionFormPage({
    super.key,
    this.editingTransaction,
  });

  final TransactionModel? editingTransaction;

  @override
  ConsumerState<TransactionFormPage> createState() =>
      _TransactionFormPageState();
}

class _TransactionFormPageState extends ConsumerState<TransactionFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _ppnRateController = TextEditingController(text: '11');
  final _pphRateController = TextEditingController(text: '2');

  late TransactionType _type;
  late FundingSource _fundingSource;
  late DateTime _transactionDate;
  String? _selectedAccountId;
  String? _selectedCategoryId;
  String? _selectedCostCenterId;
  bool _isPpn = false;
  bool _isPph = false;
  File? _receiptFile;

  bool get _isEditing => widget.editingTransaction != null;
  bool get _isResubmit =>
      widget.editingTransaction?.status == TransactionStatus.rejected;

  @override
  void initState() {
    super.initState();
    final edit = widget.editingTransaction;
    if (edit != null) {
      _type = edit.type;
      _fundingSource = edit.fundingSource;
      _transactionDate = edit.transactionDate ?? edit.createdAt;
      _selectedAccountId = edit.accountId;
      _selectedCategoryId = edit.categoryId;
      _selectedCostCenterId = edit.costCenterId;
      _isPpn = edit.isPpn;
      _isPph = edit.isPph;
      _ppnRateController.text = _formatRate(edit.ppnRate);
      _pphRateController.text = _formatRate(edit.pphRate);
      _amountController.text = CurrencyFormatter.format(
        edit.effectiveBaseAmount,
      ).replaceFirst('Rp ', '').trim();
      _descriptionController.text = edit.description;
    } else {
      _type = TransactionType.expense;
      _fundingSource = FundingSource.companyCash;
      _transactionDate = DateTime.now();
    }

    _amountController.addListener(_onCalculationChanged);
    _ppnRateController.addListener(_onCalculationChanged);
    _pphRateController.addListener(_onCalculationChanged);
  }

  String _formatRate(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toString();

  void _onCalculationChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _amountController.removeListener(_onCalculationChanged);
    _ppnRateController.removeListener(_onCalculationChanged);
    _pphRateController.removeListener(_onCalculationChanged);
    _amountController.dispose();
    _descriptionController.dispose();
    _ppnRateController.dispose();
    _pphRateController.dispose();
    super.dispose();
  }

  double get _baseAmount => CurrencyFormatter.parse(_amountController.text);
  double get _ppnRate =>
      (double.tryParse(_ppnRateController.text.replaceAll(',', '.')) ?? 11)
          .clamp(0, 100);
  double get _pphRate =>
      (double.tryParse(_pphRateController.text.replaceAll(',', '.')) ?? 2)
          .clamp(0, 100);
  double get _ppnAmount => _isPpn ? (_baseAmount * (_ppnRate / 100)) : 0;
  double get _pphAmount => _isPph ? (_baseAmount * (_pphRate / 100)) : 0;
  double get _finalAmount =>
      (_baseAmount + _ppnAmount - _pphAmount).clamp(0, double.infinity);

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _transactionDate,
      firstDate: DateTime(2023),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) {
      setState(() => _transactionDate = picked);
    }
  }

  Future<void> _submit({
    required List<AccountModel> accounts,
    required List<CategoryModel> categories,
    required List<CostCenterModel> costCenters,
  }) async {
    if (!_formKey.currentState!.validate()) return;

    final account =
        accounts.where((a) => a.id == _selectedAccountId).firstOrNull;
    final category =
        categories.where((c) => c.id == _selectedCategoryId).firstOrNull;
    final costCenter =
        costCenters.where((c) => c.id == _selectedCostCenterId).firstOrNull;

    if (account == null || category == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih akun kas/bank dan kategori transaksi.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    if (_finalAmount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Total nominal akhir harus lebih dari Rp 0.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    final outcome =
        await ref.read(transactionSubmissionProvider.notifier).submit(
              editingTransactionId: widget.editingTransaction?.id,
              existingReceiptUrl: widget.editingTransaction?.receiptUrl,
              account: account,
              category: category,
              costCenter: costCenter,
              type: _type,
              amount: _finalAmount,
              baseAmount: _baseAmount,
              isPpn: _isPpn,
              ppnRate: _ppnRate,
              ppnAmount: _ppnAmount,
              isPph: _isPph,
              pphRate: _pphRate,
              pphAmount: _pphAmount,
              fundingSource: _type == TransactionType.income
                  ? FundingSource.companyCash
                  : _fundingSource,
              transactionDate: _transactionDate,
              description: _descriptionController.text.trim(),
              receiptFile: _receiptFile,
            );

    if (!mounted) return;
    switch (outcome) {
      case TransactionSubmitOutcome.syncedOnline:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isResubmit
                  ? 'Transaksi berhasil diajukan ulang untuk persetujuan!'
                  : _isEditing
                      ? 'Perubahan transaksi berhasil disimpan!'
                      : 'Transaksi diajukan! Menunggu persetujuan.',
            ),
            backgroundColor: AppColors.success,
          ),
        );
        context.pop(true);
      case TransactionSubmitOutcome.savedOffline:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sedang offline — transaksi disimpan lokal & akan otomatis dikirim saat koneksi stabil.',
            ),
            backgroundColor: AppColors.info,
          ),
        );
        context.pop(true);
      case TransactionSubmitOutcome.failed:
        final err = ref.read(transactionSubmissionProvider).error;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              err != null
                  ? AppErrorMapper.toUserMessage(err)
                  : 'Gagal mengirim transaksi. Silakan coba lagi.',
            ),
            backgroundColor: AppColors.danger,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final costCentersAsync = ref.watch(costCentersProvider);
    final submissionState = ref.watch(transactionSubmissionProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isResubmit
              ? 'Ajukan Ulang Transaksi'
              : _isEditing
                  ? 'Edit Transaksi'
                  : 'Catat Transaksi Baru',
        ),
      ),
      body: accountsAsync.when(
        loading: () => const LoadingStateView(),
        error: (e, _) => ErrorRetryView(
          message: AppErrorMapper.toUserMessage(e),
          onRetry: () => ref.invalidate(accountsProvider),
        ),
        data: (allAccounts) => categoriesAsync.when(
          loading: () => const LoadingStateView(),
          error: (e, _) => ErrorRetryView(
            message: AppErrorMapper.toUserMessage(e),
            onRetry: () => ref.invalidate(categoriesProvider),
          ),
          data: (allCategories) {
            final costCenters = costCentersAsync.valueOrNull ?? const [];

            final filteredCategories =
                allCategories.where((c) => c.type == _type).toList();

            // Jika sumber dana Kas Kecil, prioritaskan akun petty cash
            final pettyAccounts =
                allAccounts.where((a) => a.isPettyCash).toList();
            final availableAccounts =
                (_type == TransactionType.expense &&
                        _fundingSource == FundingSource.pettyCash &&
                        pettyAccounts.isNotEmpty)
                    ? pettyAccounts
                    : allAccounts;

            if (_selectedAccountId == null ||
                !availableAccounts.any((a) => a.id == _selectedAccountId)) {
              _selectedAccountId =
                  availableAccounts.isNotEmpty ? availableAccounts.first.id : null;
            }
            if (_selectedCategoryId == null ||
                !filteredCategories.any((c) => c.id == _selectedCategoryId)) {
              _selectedCategoryId = filteredCategories.isNotEmpty
                  ? filteredCategories.first.id
                  : null;
            }
            if (_selectedCostCenterId == null && costCenters.isNotEmpty) {
              _selectedCostCenterId = costCenters.first.id;
            }

            final editTrx = widget.editingTransaction;

            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_isResubmit &&
                        (editTrx?.rejectionNote ?? '').isNotEmpty) ...[
                      AppCard(
                        borderColor: AppColors.danger.withValues(alpha: 0.45),
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              color: AppColors.danger,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Catatan Revisi Manager',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.danger,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    editTrx!.rejectionNote!,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const AppFieldLabel('Jenis Transaksi'),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<TransactionType>(
                              segments: const [
                                ButtonSegment(
                                  value: TransactionType.expense,
                                  label: Text('Pengeluaran'),
                                  icon: Icon(
                                    Icons.arrow_upward_rounded,
                                    size: 16,
                                  ),
                                ),
                                ButtonSegment(
                                  value: TransactionType.income,
                                  label: Text('Pemasukan'),
                                  icon: Icon(
                                    Icons.arrow_downward_rounded,
                                    size: 16,
                                  ),
                                ),
                              ],
                              selected: {_type},
                              onSelectionChanged: (selection) {
                                setState(() {
                                  _type = selection.first;
                                  _selectedCategoryId = null;
                                  if (_type == TransactionType.income) {
                                    _fundingSource = FundingSource.companyCash;
                                  }
                                });
                              },
                            ),
                          ),
                          const SizedBox(height: 18),

                          // Sumber Dana (Khusus Pengeluaran: Kas Perusahaan / Kas Kecil / Reimbursement)
                          if (_type == TransactionType.expense) ...[
                            const AppFieldLabel(
                              'Sumber Dana (Kas / Petty Cash / Reimburse)',
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: FundingSource.values.map((src) {
                                final selected = _fundingSource == src;
                                return ChoiceChip(
                                  label: Text(
                                    src == FundingSource.companyCash
                                        ? 'Kas Perusahaan'
                                        : src == FundingSource.pettyCash
                                            ? 'Kas Kecil'
                                            : 'Reimbursement',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: selected
                                          ? Colors.white
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                  selected: selected,
                                  selectedColor: AppColors.heroDark,
                                  backgroundColor: AppColors.surface,
                                  side: BorderSide(
                                    color: selected
                                        ? AppColors.heroDark
                                        : AppColors.borderStrong,
                                  ),
                                  showCheckmark: false,
                                  onSelected: (_) {
                                    setState(() {
                                      _fundingSource = src;
                                      _selectedAccountId = null;
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                            if (_fundingSource ==
                                FundingSource.reimbursement) ...[
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AppColors.background,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: const Text(
                                  'Transaksi pakai uang pribadi karyawan. Saat disetujui, saldo kas perusahaan belum berkurang dan otomatis tercatat sebagai Utang Reimbursement ke karyawan.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),
                          ],

                          AppTextField(
                            label: 'Nominal Dasar / DPP (Rupiah)',
                            controller: _amountController,
                            hintText: '0',
                            prefixText: 'Rp ',
                            keyboardType: TextInputType.number,
                            inputFormatters: [RupiahInputFormatter()],
                            validator: AppValidators.positiveAmount,
                          ),
                          const SizedBox(height: 16),

                          // Perhitungan Pajak Dasar (PPN & PPh)
                          Material(
                            color: AppColors.background,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: const BorderSide(color: AppColors.border),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Perhitungan Pajak Dasar (Opsional)',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  activeColor: AppColors.heroDark,
                                  value: _isPpn,
                                  onChanged: (v) =>
                                      setState(() => _isPpn = v ?? false),
                                  title: Text(
                                    _type == TransactionType.income
                                        ? 'Kenakan PPN Keluaran'
                                        : 'Termasuk PPN Masukan',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  secondary: SizedBox(
                                    width: 72,
                                    child: TextFormField(
                                      controller: _ppnRateController,
                                      enabled: _isPpn,
                                      validator: _isPpn
                                          ? AppValidators.taxRate
                                          : null,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      textAlign: TextAlign.right,
                                      decoration: const InputDecoration(
                                        suffixText: '%',
                                        isDense: true,
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 8,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  activeColor: AppColors.heroDark,
                                  value: _isPph,
                                  onChanged: (v) =>
                                      setState(() => _isPph = v ?? false),
                                  title: const Text(
                                    'Potongan PPh (PPh 23 / UMKM)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  secondary: SizedBox(
                                    width: 72,
                                    child: TextFormField(
                                      controller: _pphRateController,
                                      enabled: _isPph,
                                      validator: _isPph
                                          ? AppValidators.taxRate
                                          : null,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      textAlign: TextAlign.right,
                                      decoration: const InputDecoration(
                                        suffixText: '%',
                                        isDense: true,
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 8,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (_isPpn || _isPph) ...[
                                  const Divider(height: 16),
                                  _TaxSummaryLine(
                                    'DPP',
                                    _baseAmount,
                                  ),
                                  if (_isPpn)
                                    _TaxSummaryLine(
                                      '+ PPN (${_formatRate(_ppnRate)}%)',
                                      _ppnAmount,
                                      color: AppColors.info,
                                    ),
                                  if (_isPph)
                                    _TaxSummaryLine(
                                      '- PPh (${_formatRate(_pphRate)}%)',
                                      -_pphAmount,
                                      color: AppColors.warning,
                                    ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        'Total Nominal Akhir',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      CurrencyText(
                                        _finalAmount,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          ),
                          const SizedBox(height: 18),

                          const AppFieldLabel('Tanggal Transaksi'),
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: _pickDate,
                            borderRadius: BorderRadius.circular(12),
                            child: InputDecorator(
                              decoration: const InputDecoration(
                                prefixIcon: Icon(
                                  Icons.calendar_today_outlined,
                                  size: 18,
                                ),
                                suffixIcon: Icon(Icons.arrow_drop_down_rounded),
                              ),
                              child: Text(
                                DateFormatter.shortDate(_transactionDate),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),

                          AppFieldLabel(
                            _fundingSource == FundingSource.reimbursement
                                ? 'Akun Pencatatan Referensi'
                                : 'Akun Kas / Bank / E-Wallet',
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            key: ValueKey(
                              'acc-$_fundingSource-${availableAccounts.length}-$_selectedAccountId',
                            ),
                            initialValue: _selectedAccountId,
                            isExpanded: true,
                            items: availableAccounts
                                .map(
                                  (a) => DropdownMenuItem(
                                    value: a.id,
                                    child: Text(
                                      '${a.name} (${a.displayType})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _selectedAccountId = v),
                          ),
                          const SizedBox(height: 18),

                          const AppFieldLabel('Kategori Transaksi'),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            key: ValueKey(
                              'cat-$_type-${filteredCategories.length}-$_selectedCategoryId',
                            ),
                            initialValue: _selectedCategoryId,
                            isExpanded: true,
                            items: filteredCategories
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c.id,
                                    child: Text(
                                      c.displayLabel,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _selectedCategoryId = v),
                          ),

                          if (costCenters.isNotEmpty) ...[
                            const SizedBox(height: 18),
                            const AppFieldLabel(
                              'Cost Center (Divisi / Proyek)',
                              isRequired: false,
                            ),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<String>(
                              key: ValueKey(
                                'cc-${costCenters.length}-$_selectedCostCenterId',
                              ),
                              initialValue: _selectedCostCenterId,
                              isExpanded: true,
                              items: costCenters
                                  .map(
                                    (cc) => DropdownMenuItem(
                                      value: cc.id,
                                      child: Text(
                                        cc.displayLabel,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) =>
                                  setState(() => _selectedCostCenterId = v),
                            ),
                          ],
                          const SizedBox(height: 18),

                          AppTextField(
                            label: 'Keterangan / Deskripsi',
                            controller: _descriptionController,
                            hintText:
                                'Contoh: Pembelian BBM pengiriman atau pelunasan invoice',
                            maxLines: 3,
                            validator: (v) =>
                                AppValidators.requiredText(v, 'Keterangan'),
                          ),
                          const SizedBox(height: 18),

                          if (_isEditing &&
                              (editTrx?.receiptUrl ?? '').isNotEmpty &&
                              _receiptFile == null) ...[
                            const AppFieldLabel(
                              'Foto Bukti Sebelumnya (Opsional diganti di bawah)',
                              isRequired: false,
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: ReceiptImageWidget(
                                receiptUrl: editTrx!.receiptUrl!,
                                height: 150,
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],

                          ReceiptPickerBox(
                            onChanged: (file) =>
                                setState(() => _receiptFile = file),
                          ),
                          const SizedBox(height: 24),

                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.heroDark,
                            ),
                            onPressed: submissionState.isLoading
                                ? null
                                : () => _submit(
                                      accounts: availableAccounts,
                                      categories: filteredCategories,
                                      costCenters: costCenters,
                                    ),
                            icon: submissionState.isLoading
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(
                                    _isResubmit
                                        ? Icons.refresh_rounded
                                        : Icons.send_rounded,
                                    size: 18,
                                  ),
                            label: Text(
                              submissionState.isLoading
                                  ? 'Memproses...'
                                  : _isResubmit
                                      ? 'Ajukan Ulang Transaksi'
                                      : _isEditing
                                          ? 'Simpan Perubahan'
                                          : 'Ajukan Transaksi',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TaxSummaryLine extends StatelessWidget {
  const _TaxSummaryLine(this.label, this.amount, {this.color});

  final String label;
  final double amount;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          CurrencyText(
            amount,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: color ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
