import 'package:cake_wallet/dev/dummy_funds/dummy_funds_store.dart';
import 'package:cake_wallet/src/screens/base_page.dart';
import 'package:cake_wallet/src/widgets/primary_button.dart';
import 'package:cake_wallet/store/app_store.dart';
import 'package:cw_core/wallet_type.dart';
import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:intl/intl.dart';

class DummyFundsPage extends BasePage {
  DummyFundsPage({required this.store, required this.appStore});

  final DummyFundsStore store;
  final AppStore appStore;

  @override
  String? get title => '[dev] Dummy funds';

  @override
  Widget body(BuildContext context) {
    if (!store.isAvailable) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Dummy funds are available only in development and test builds.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final wallet = appStore.wallet;
    if (wallet == null || wallet.type != WalletType.monero) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Open a Monero wallet to add simulated XMR receives.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return _DummyFundsForm(store: store, walletId: wallet.id, accountIndex: wallet.currentAccountIndex);
  }
}

class _DummyFundsForm extends StatefulWidget {
  const _DummyFundsForm({
    required this.store,
    required this.walletId,
    required this.accountIndex,
  });

  final DummyFundsStore store;
  final String walletId;
  final int accountIndex;

  @override
  State<_DummyFundsForm> createState() => _DummyFundsFormState();
}

class _DummyFundsFormState extends State<_DummyFundsForm> {
  final TextEditingController _amountController = TextEditingController();
  DummyMoneroNetwork _network = DummyMoneroNetwork.mainnet;
  String? _error;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final error = await widget.store.addIncoming(
      walletId: widget.walletId,
      accountIndex: widget.accountIndex,
      network: _network,
      amountText: _amountController.text,
    );
    if (!mounted) return;
    setState(() => _error = error);
    if (error == null) _amountController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Observer(
      builder: (_) {
        final entries = widget.store.entriesFor(
          walletId: widget.walletId,
          accountIndex: widget.accountIndex,
        );
        final total = widget.store.totalFor(
          walletId: widget.walletId,
          accountIndex: widget.accountIndex,
        );
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Text(
              'Simulated incoming XMR for this account. It is stored only in app preferences, shown on the portfolio, balance, history, and transaction detail screens, and kept out of the real balance used for sending.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Nothing is broadcast, synced, or written to the wallet file or private keys.',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<DummyMoneroNetwork>(
              initialValue: _network,
              decoration: const InputDecoration(labelText: 'Network'),
              items: [
                for (final network in DummyMoneroNetwork.values)
                  DropdownMenuItem(value: network, child: Text(network.label)),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _network = value);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount (XMR)',
                hintText: '0.00',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            PrimaryButton(
              text: 'Add simulated receive',
              color: theme.colorScheme.primary,
              textColor: theme.colorScheme.onPrimary,
              onPressed: () {
                _add();
              },
            ),
            const SizedBox(height: 24),
            Text(
              'This account: ${total.toString()} XMR simulated',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (entries.isEmpty)
              Text('No simulated receives yet.', style: theme.textTheme.bodyMedium)
            else
              for (final entry in entries.reversed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('+${entry.amountRaw} XMR · ${entry.network.label}'),
                  subtitle: Text(DateFormat('d MMM yyyy, HH:mm').format(entry.createdAt.toLocal())),
                  trailing: IconButton(
                    tooltip: 'Remove simulated receive',
                    onPressed: () {
                      widget.store.remove(walletId: widget.walletId, id: entry.id);
                    },
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
            if (entries.isNotEmpty) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  widget.store.clearWallet(widget.walletId);
                },
                child: const Text('Clear simulated funds for this wallet'),
              ),
            ],
          ],
        );
      },
    );
  }
}
