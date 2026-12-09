import 'dart:convert';

import 'package:cake_wallet/entities/preferences_key.dart';
import 'package:cake_wallet/utils/feature_flag.dart';
import 'package:cw_core/amount/money.dart';
import 'package:cw_core/balance.dart';
import 'package:cw_core/crypto_currency.dart';
import 'package:cw_core/transaction_direction.dart';
import 'package:cw_core/transaction_info.dart';
import 'package:mobx/mobx.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local simulated receives. They are never written to a wallet database,
/// transaction history, node, or key store, and they are ignored unless this
/// process was built with developer options (debug, profile, or an explicit
/// `hasDevOptions` define).
class DummyFundsStore {
  DummyFundsStore(SharedPreferences preferences)
      : _preferences = preferences,
        _active = FeatureFlag.hasDevOptions {
    if (_active) {
      _load();
    }
  }

  DummyFundsStore.disabled()
      : _preferences = null,
        _active = false;

  final SharedPreferences? _preferences;
  final bool _active;
  static int _sequence = 0;
  final Observable<int> revision = Observable(0);
  final Map<String, List<DummyFundsEntry>> _entries = {};

  bool get isAvailable => _active && FeatureFlag.hasDevOptions;

  List<DummyFundsEntry> entriesFor({
    required String walletId,
    required int accountIndex,
  }) {
    revision.value;
    if (!isAvailable) return const [];
    return List<DummyFundsEntry>.unmodifiable(
      (_entries[walletId] ?? const []).where((entry) => entry.accountIndex == accountIndex),
    );
  }

  Money totalFor({
    required String walletId,
    required int accountIndex,
  }) {
    revision.value;
    if (!isAvailable) return Money.zero(CryptoCurrency.xmr);
    var total = Money.zero(CryptoCurrency.xmr);
    for (final entry in _entries[walletId] ?? const <DummyFundsEntry>[]) {
      if (entry.accountIndex == accountIndex) {
        total += entry.amount;
      }
    }
    return total;
  }

  List<TransactionInfo> transactionsFor({
    required String walletId,
    required int accountIndex,
  }) =>
      entriesFor(walletId: walletId, accountIndex: accountIndex)
          .map(DummyTransactionInfo.fromEntry)
          .toList();

  /// Returns an error message, or null when the simulated receive was saved.
  Future<String?> addIncoming({
    required String walletId,
    required int accountIndex,
    required DummyMoneroNetwork network,
    required String amountText,
  }) async {
    if (!isAvailable) {
      return 'Dummy funds are available only in development and test builds.';
    }
    if (walletId.isEmpty) {
      return 'Open a wallet before adding simulated funds.';
    }

    final parsed = _parseAmount(amountText);
    if (parsed.error != null) return parsed.error;

    final entry = DummyFundsEntry(
      id: 'dummy-${DateTime.now().toUtc().microsecondsSinceEpoch}-${_sequence++}',
      walletId: walletId,
      accountIndex: accountIndex,
      network: network,
      amountRaw: parsed.canonical!,
      createdAt: DateTime.now().toUtc(),
      note: '',
    );
    _entries.putIfAbsent(walletId, () => []).add(entry);
    await _persist();
    return null;
  }

  Future<void> updateNote({
    required String walletId,
    required String id,
    required String note,
  }) async {
    if (!isAvailable) return;
    final entries = _entries[walletId];
    if (entries == null) return;
    final index = entries.indexWhere((entry) => entry.id == id);
    if (index < 0) return;
    entries[index] = entries[index].copyWith(note: note);
    await _persist();
  }

  Future<void> remove({required String walletId, required String id}) async {
    if (!isAvailable) return;
    _entries[walletId]?.removeWhere((entry) => entry.id == id);
    await _persist();
  }

  Future<void> clearWallet(String walletId) async {
    if (!isAvailable) return;
    _entries.remove(walletId);
    await _persist();
  }

  Future<void> _persist() async {
    final preferences = _preferences;
    if (!isAvailable || preferences == null) return;
    final encoded = jsonEncode({
      for (final walletId in _entries.keys)
        walletId: _entries[walletId]!.map((entry) => entry.toJson()).toList(),
    });
    await preferences.setString(PreferencesKey.devDummyFunds, encoded);
    runInAction(() => revision.value++);
  }

  void _load() {
    final raw = _preferences?.getString(PreferencesKey.devDummyFunds);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      decoded.forEach((key, value) {
        if (key is! String || value is! List) return;
        final entries = <DummyFundsEntry>[];
        for (final item in value) {
          if (item is! Map) continue;
          final entry = DummyFundsEntry.tryParse(item, walletId: key);
          if (entry != null) entries.add(entry);
        }
        if (entries.isNotEmpty) _entries[key] = entries;
      });
    } catch (_) {
      _entries.clear();
    }
  }
}

enum DummyMoneroNetwork {
  mainnet('Mainnet'),
  stagenet('Stagenet'),
  testnet('Testnet');

  const DummyMoneroNetwork(this.label);

  final String label;

  static DummyMoneroNetwork? parse(String? raw) {
    for (final value in DummyMoneroNetwork.values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}

class DummyFundsEntry {
  const DummyFundsEntry({
    required this.id,
    required this.walletId,
    required this.accountIndex,
    required this.network,
    required this.amountRaw,
    required this.createdAt,
    required this.note,
  });

  final String id;
  final String walletId;
  final int accountIndex;
  final DummyMoneroNetwork network;
  final String amountRaw;
  final DateTime createdAt;
  final String note;

  Money get amount => Money.parse(amountRaw, CryptoCurrency.xmr);

  DummyFundsEntry copyWith({String? note}) => DummyFundsEntry(
        id: id,
        walletId: walletId,
        accountIndex: accountIndex,
        network: network,
        amountRaw: amountRaw,
        createdAt: createdAt,
        note: note ?? this.note,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'accountIndex': accountIndex,
        'asset': 'xmr',
        'network': network.name,
        'amount': amountRaw,
        'createdAt': createdAt.toIso8601String(),
        'note': note,
      };

  static DummyFundsEntry? tryParse(Map<dynamic, dynamic> json, {required String walletId}) {
    final id = json['id'];
    final amountRaw = json['amount'];
    final createdAtRaw = json['createdAt'];
    final network = DummyMoneroNetwork.parse(json['network'] as String?);
    final accountIndex = json['accountIndex'];
    if (id is! String || !id.startsWith('dummy-')) return null;
    if (json['asset'] != 'xmr') return null;
    if (amountRaw is! String || network == null || accountIndex is! int) return null;
    if (createdAtRaw is! String) return null;
    final createdAt = DateTime.tryParse(createdAtRaw);
    final amount = Money.tryParse(amountRaw, CryptoCurrency.xmr);
    if (createdAt == null || amount == null || amount.amount <= BigInt.zero) return null;
    final note = json['note'];
    return DummyFundsEntry(
      id: id,
      walletId: walletId,
      accountIndex: accountIndex,
      network: network,
      amountRaw: amountRaw,
      createdAt: createdAt.toUtc(),
      note: note is String ? note : '',
    );
  }
}

class DummyTransactionInfo extends TransactionInfo {
  DummyTransactionInfo.fromEntry(DummyFundsEntry entry) {
    id = entry.id;
    txHash = entry.id;
    amount = entry.amount;
    direction = TransactionDirection.incoming;
    isPending = false;
    date = entry.createdAt.toLocal();
    confirmations = 10;
    additionalInfo = {
      'dummy': true,
      'network': entry.network.label,
      'asset': 'XMR',
      'note': entry.note,
      'walletId': entry.walletId,
    };
  }
}

bool isDummyTransaction(TransactionInfo transaction) => transaction.additionalInfo['dummy'] == true;

/// Display-only balance. [real] is returned unchanged when there is nothing to add.
Balance applyDummyToBalance({
  required CryptoCurrency currency,
  required Balance real,
  required Money extra,
}) {
  if (extra.isZero || currency != CryptoCurrency.xmr || real.available.currency != CryptoCurrency.xmr) {
    return real;
  }
  return _OverlayBalance(
    available: real.available + extra,
    unavailable: real.unavailable,
    secondAvailable: real.secondAvailable,
    secondUnavailable: real.secondUnavailable,
    frozen: real.frozen,
  );
}

Money applyDummyToMoney(Money real, Money extra) {
  if (extra.isZero || real.currency != extra.currency) return real;
  return real + extra;
}

class _OverlayBalance extends Balance {
  const _OverlayBalance({
    required Money available,
    required Money unavailable,
    Money? secondAvailable,
    Money? secondUnavailable,
    Money? frozen,
  }) : super(
          available,
          unavailable,
          secondAvailable: secondAvailable,
          secondUnavailable: secondUnavailable,
          frozen: frozen,
        );
}

class _ParsedAmount {
  const _ParsedAmount({this.canonical, this.error});

  final String? canonical;
  final String? error;
}

_ParsedAmount _parseAmount(String raw) {
  final normalized = raw.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d+(\.\d{1,12})?$').hasMatch(normalized)) {
    return const _ParsedAmount(error: 'Enter an XMR amount with up to 12 decimal places.');
  }
  final amount = Money.tryParse(normalized, CryptoCurrency.xmr);
  if (amount == null || amount.amount <= BigInt.zero) {
    return const _ParsedAmount(error: 'Enter an amount greater than 0.');
  }
  return _ParsedAmount(canonical: normalized);
}
