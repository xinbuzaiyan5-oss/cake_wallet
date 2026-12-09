import 'package:cake_wallet/dev/dummy_funds/dummy_funds_store.dart';
import 'package:cake_wallet/entities/preferences_key.dart';
import 'package:cw_core/amount/money.dart';
import 'package:cw_core/balance.dart';
import 'package:cw_core/crypto_currency.dart';
import 'package:cw_core/transaction_direction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestBalance extends Balance {
  _TestBalance(Money available, Money unavailable) : super(available, unavailable);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
  });

  test('persists simulated receives per wallet and account without touching other ledgers', () async {
    final store = DummyFundsStore(preferences);

    expect(
      await store.addIncoming(
        walletId: 'wallet-a',
        accountIndex: 0,
        network: DummyMoneroNetwork.mainnet,
        amountText: '1.25',
      ),
      isNull,
    );
    expect(
      await store.addIncoming(
        walletId: 'wallet-a',
        accountIndex: 1,
        network: DummyMoneroNetwork.stagenet,
        amountText: '0.5',
      ),
      isNull,
    );
    expect(
      await store.addIncoming(
        walletId: 'wallet-b',
        accountIndex: 0,
        network: DummyMoneroNetwork.testnet,
        amountText: '2',
      ),
      isNull,
    );

    expect(
      store.totalFor(walletId: 'wallet-a', accountIndex: 0),
      Money.parse('1.25', CryptoCurrency.xmr),
    );
    expect(store.entriesFor(walletId: 'wallet-a', accountIndex: 1).single.network,
        DummyMoneroNetwork.stagenet);

    final restored = DummyFundsStore(await SharedPreferences.getInstance());
    expect(
      restored.totalFor(walletId: 'wallet-a', accountIndex: 0),
      Money.parse('1.25', CryptoCurrency.xmr),
    );
    expect(
      restored.totalFor(walletId: 'wallet-b', accountIndex: 0),
      Money.parse('2', CryptoCurrency.xmr),
    );
    expect(preferences.getString(PreferencesKey.devDummyFunds), contains('wallet-a'));

    final transaction = restored
        .transactionsFor(walletId: 'wallet-a', accountIndex: 0)
        .single;
    expect(transaction.id, startsWith('dummy-'));
    expect(transaction.direction, TransactionDirection.incoming);
    expect(transaction.isPending, isFalse);
    expect(isDummyTransaction(transaction), isTrue);
    expect(transaction.additionalInfo['network'], 'Mainnet');
    expect(transaction.additionalInfo['asset'], 'XMR');

    await restored.updateNote(walletId: 'wallet-a', id: transaction.id, note: 'lab top-up');
    final noted = DummyFundsStore(await SharedPreferences.getInstance())
        .transactionsFor(walletId: 'wallet-a', accountIndex: 0)
        .single;
    expect(noted.additionalInfo['note'], 'lab top-up');

    await restored.remove(walletId: 'wallet-a', id: transaction.id);
    expect(
      DummyFundsStore(await SharedPreferences.getInstance())
          .entriesFor(walletId: 'wallet-a', accountIndex: 0),
      isEmpty,
    );
  });

  test('rejects invalid amounts and stays empty when disabled', () async {
    final store = DummyFundsStore(preferences);
    expect(
      await store.addIncoming(
        walletId: 'wallet-a',
        accountIndex: 0,
        network: DummyMoneroNetwork.mainnet,
        amountText: '-1',
      ),
      isNotNull,
    );
    expect(store.entriesFor(walletId: 'wallet-a', accountIndex: 0), isEmpty);

    final disabled = DummyFundsStore.disabled();
    expect(
      await disabled.addIncoming(
        walletId: 'wallet-a',
        accountIndex: 0,
        network: DummyMoneroNetwork.mainnet,
        amountText: '3',
      ),
      isNotNull,
    );
    expect(disabled.totalFor(walletId: 'wallet-a', accountIndex: 0).isZero, isTrue);
    expect(preferences.getString(PreferencesKey.devDummyFunds), isNull);
  });

  test('balance overlay adds simulated XMR and leaves the real balance object unchanged', () {
    final realAvailable = Money.parse('4', CryptoCurrency.xmr);
    final real = _TestBalance(realAvailable, Money.parse('1', CryptoCurrency.xmr));
    final shown = applyDummyToBalance(
      currency: CryptoCurrency.xmr,
      real: real,
      extra: Money.parse('0.5', CryptoCurrency.xmr),
    );

    expect(real.available, realAvailable);
    expect(shown.available, Money.parse('4.5', CryptoCurrency.xmr));
    expect(shown.unavailable, Money.parse('1', CryptoCurrency.xmr));
    expect(
      applyDummyToMoney(Money.parse('2', CryptoCurrency.btc), Money.parse('1', CryptoCurrency.xmr)),
      Money.parse('2', CryptoCurrency.btc),
    );
  });
}
