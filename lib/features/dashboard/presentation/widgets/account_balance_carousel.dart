import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/features/transactions/domain/account_model.dart';
import 'package:flutter/material.dart';

class AccountBalanceCarousel extends StatelessWidget {
  const AccountBalanceCarousel({
    super.key,
    required this.accounts,
    this.onTapAccount,
  });

  final List<AccountModel> accounts;
  final ValueChanged<AccountModel>? onTapAccount;

  IconData _iconFor(AccountModel account) {
    if (account.isPettyCash) return Icons.savings_outlined;
    switch (account.type) {
      case AccountType.kas:
        return Icons.payments_outlined;
      case AccountType.bank:
        return Icons.account_balance_outlined;
      case AccountType.ewallet:
        return Icons.qr_code_2_rounded;
    }
  }

  Color _colorFor(AccountModel account) {
    if (account.isPettyCash) return AppColors.warning;
    switch (account.type) {
      case AccountType.kas:
        return AppColors.accent;
      case AccountType.bank:
        return AppColors.primary;
      case AccountType.ewallet:
        return AppColors.info;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (accounts.isEmpty) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: accounts.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final account = accounts[index];
          final color = _colorFor(account);
          return SizedBox(
            width: 212,
            child: AppCard(
              onTap: onTapAccount != null ? () => onTapAccount!(account) : null,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(_iconFor(account), size: 17, color: color),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          account.displayType,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      if (onTapAccount != null)
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: AppColors.textMuted,
                        ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.accountNumber != null &&
                                account.accountNumber!.isNotEmpty
                            ? '${account.name} • ${account.accountNumber}'
                            : account.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      CurrencyText(
                        account.balance,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
