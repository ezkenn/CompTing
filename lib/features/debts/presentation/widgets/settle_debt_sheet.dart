import 'dart:io';

import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/utils/currency_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/app_text_field.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/debts/data/debt_repository.dart';
import 'package:compting/features/debts/domain/debt_model.dart';
import 'package:compting/features/debts/presentation/providers/debt_provider.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:compting/features/transactions/presentation/widgets/receipt_picker_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SettleDebtSheet extends ConsumerStatefulWidget {
  const SettleDebtSheet({super.key, required this.debt});

  final DebtModel debt;

  static Future<void> show(BuildContext context, {required DebtModel debt}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SettleDebtSheet(debt: debt),
    );
  }

  @override
  ConsumerState<SettleDebtSheet> createState() => _SettleDebtSheetState();
}

class _SettleDebtSheetState extends ConsumerState<SettleDebtSheet> {
  final _amountController = TextEditingController();
  String? _selectedAccountId;
  File? _proofFile;

  @override
  void initState() {
    super.initState();
    _amountController.text = CurrencyFormatter.format(
      widget.debt.remainingAmount,
    ).replaceFirst('Rp ', '').trim();
    _amountController.addListener(_onAmountChanged);
  }

  void _onAmountChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _amountController.removeListener(_onAmountChanged);
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_selectedAccountId == null) return;
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final payAmount = CurrencyFormatter.parse(_amountController.text);
    if (payAmount <= 0 || payAmount > widget.debt.remainingAmount) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Nominal pembayaran harus antara Rp 1 s.d. ${CurrencyFormatter.format(widget.debt.remainingAmount)}',
          ),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    final requiresApproval = DebtRepository.requiresManagerApproval(
      debt: widget.debt,
      actor: user,
      paymentAmount: payAmount,
    );

    final ok = requiresApproval
        ? await ref.read(debtActionProvider.notifier).requestPaymentApproval(
              debt: widget.debt,
              accountId: _selectedAccountId!,
              paymentAmount: payAmount,
              proofFile: _proofFile,
            )
        : await ref.read(debtActionProvider.notifier).settle(
              debt: widget.debt,
              accountId: _selectedAccountId!,
              paymentAmount: payAmount,
              proofFile: _proofFile,
            );

    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            requiresApproval
                ? 'Nominal > Rp 5.000.000 — pengajuan pembayaran dikirim ke Manager untuk persetujuan.'
                : payAmount >= widget.debt.remainingAmount
                    ? '${widget.debt.partyName} ditandai Lunas & kas otomatis tercatat!'
                    : 'Pembayaran sebagian (${CurrencyFormatter.format(payAmount)}) berhasil dicatat!',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } else {
      final err = ref.read(debtActionProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err != null
                ? AppErrorMapper.toUserMessage(err)
                : 'Gagal memproses pembayaran. Silakan coba lagi.',
          ),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final accountsAsync = ref.watch(accountsProvider);
    final actionState = ref.watch(debtActionProvider);
    final isPiutang = widget.debt.type == DebtType.piutang;
    final payAmount = CurrencyFormatter.parse(_amountController.text);
    final requiresApproval = user != null &&
        DebtRepository.requiresManagerApproval(
          debt: widget.debt,
          actor: user,
          paymentAmount: payAmount,
        );

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          16,
          24,
          24 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: accountsAsync.when(
          loading: () => const SizedBox(
            height: 160,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Text(AppErrorMapper.toUserMessage(e)),
          data: (accounts) {
            _selectedAccountId ??=
                accounts.isNotEmpty ? accounts.first.id : null;

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.borderStrong,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  widget.debt.isReimbursement
                      ? 'Bayar Reimbursement Karyawan'
                      : isPiutang
                          ? 'Catat Pembayaran Piutang'
                          : 'Bayar Utang Supplier',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${widget.debt.partyName} • Mendukung pembayaran penuh maupun sebagian (parsial).',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Sisa Tagihan',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      CurrencyText(
                        widget.debt.remainingAmount,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: isPiutang
                              ? AppColors.success
                              : AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Nominal Pembayaran Sekarang',
                  controller: _amountController,
                  prefixText: 'Rp ',
                  keyboardType: TextInputType.number,
                  inputFormatters: [RupiahInputFormatter()],
                ),
                const SizedBox(height: 14),
                AppFieldLabel(
                  isPiutang
                      ? 'Masuk ke Akun Kas/Bank'
                      : 'Bayar dari Akun Kas/Bank',
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _selectedAccountId,
                  isExpanded: true,
                  items: accounts
                      .map(
                        (a) => DropdownMenuItem(
                          value: a.id,
                          child: Text(
                            '${a.name} (${CurrencyFormatter.formatCompact(a.balance)})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _selectedAccountId = v),
                ),
                const SizedBox(height: 14),
                ReceiptPickerBox(
                  onChanged: (file) => _proofFile = file,
                ),
                if (requiresApproval) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.45),
                      ),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.verified_user_outlined,
                          size: 19,
                          color: AppColors.warning,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Otomatis Memerlukan Approval Manager',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Pembayaran utang di atas Rp 5.000.000 otomatis diajukan ke Manager sebelum saldo kas dipotong.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                  ),
                  onPressed: actionState.isLoading ? null : _confirm,
                  icon: Icon(
                    requiresApproval
                        ? Icons.send_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 18,
                  ),
                  label: Text(
                    actionState.isLoading
                        ? 'Memproses...'
                        : requiresApproval
                            ? 'Ajukan Pembayaran ke Manager'
                            : 'Simpan Pembayaran',
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
