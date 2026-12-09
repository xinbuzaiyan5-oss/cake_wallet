import "package:cake_wallet/dev/dummy_funds/dummy_funds_store.dart";
import "package:cake_wallet/view_model/wallet_account_list/account_list_item.dart";
import "package:cake_wallet/view_model/wallet_account_list/wallet_account_label.dart";
import "package:collection/collection.dart";
import "package:cw_core/account_wallet.dart";
import "package:cw_core/crypto_currency.dart";
import "package:mobx/mobx.dart";

part "wallet_account_list_view_model.g.dart";

class WalletAccountListViewModel = WalletAccountListViewModelBase with _$WalletAccountListViewModel;

abstract class WalletAccountListViewModelBase with Store {
  WalletAccountListViewModelBase(this._wallet, {DummyFundsStore? dummyFunds})
      : _dummyFunds = dummyFunds ?? DummyFundsStore.disabled();

  final AccountWallet _wallet;
  final DummyFundsStore _dummyFunds;

  CryptoCurrency get currency => _wallet.currency;

  @computed
  List<AccountListItem> get accounts => [
        for (final account in _wallet.walletAccounts)
          AccountListItem(
            id: account.index,
            label: account.displayLabel,
            balance: applyDummyToMoney(
              account.balance.total,
              _dummyFunds.totalFor(walletId: _wallet.id, accountIndex: account.index),
            ),
            isSelected: account.index == _wallet.currentAccountIndex,
          ),
      ];

  @computed
  AccountListItem? get selectedAccount => accounts.firstWhereOrNull((item) => item.isSelected);

  Future<void> select(AccountListItem item) => _wallet.setCurrentAccount(item.id);
}
