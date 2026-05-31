import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/asset_type.dart';
import '../models/position.dart';
import '../state/app_state.dart';

class LogTransactionScreen extends StatefulWidget {
  const LogTransactionScreen({
    super.key,
    this.initialSymbol,
    this.initialSide = TxnSide.buy,
    this.initialAssetType,
  });

  final String? initialSymbol;
  final TxnSide initialSide;
  final AssetType? initialAssetType;

  @override
  State<LogTransactionScreen> createState() => _LogTransactionScreenState();
}

class _LogTransactionScreenState extends State<LogTransactionScreen> {
  final _symbolCtrl = TextEditingController();
  final _sharesCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  late TxnSide _side;
  late AssetType _assetType;
  DateTime _at = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _side = widget.initialSide;
    _assetType = widget.initialAssetType ??
        (widget.initialSymbol != null
            ? AssetType.guessFromTicker(widget.initialSymbol!)
            : AssetType.stock);
    if (widget.initialSymbol != null) {
      _symbolCtrl.text = widget.initialSymbol!;
    }
    // If a current quote is loaded for this symbol, pre-fill price + type.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final app = context.read<AppState>();
      if (widget.initialSymbol != null) {
        final s = app.signalFor(widget.initialSymbol!);
        if (s != null) {
          if (s.quote != null) {
            _priceCtrl.text = s.quote!.price.toStringAsFixed(2);
          }
          setState(() => _assetType = s.assetType);
        } else {
          final pos = app.positionFor(widget.initialSymbol!);
          if (pos != null) {
            setState(() => _assetType = pos.assetType);
          }
        }
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _at,
      firstDate: DateTime(2010),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _at = picked);
  }

  Future<void> _save() async {
    final symbol = _symbolCtrl.text.trim().toUpperCase();
    final shares = double.tryParse(_sharesCtrl.text.trim());
    final price = double.tryParse(_priceCtrl.text.trim());
    if (symbol.isEmpty || shares == null || price == null || shares <= 0 || price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter symbol, shares, and price')),
      );
      return;
    }
    setState(() => _saving = true);
    final app = context.read<AppState>();
    try {
      if (_side == TxnSide.buy) {
        await app.logBuy(
          symbol: symbol,
          assetType: _assetType,
          shares: shares,
          price: price,
          at: _at,
          note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        );
      } else {
        await app.logSell(
          symbol: symbol,
          shares: shares,
          price: price,
          at: _at,
          note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_side == TxnSide.buy ? 'Log buy' : 'Log sell')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<TxnSide>(
            segments: const [
              ButtonSegment(value: TxnSide.buy, label: Text('Buy')),
              ButtonSegment(value: TxnSide.sell, label: Text('Sell')),
            ],
            selected: {_side},
            onSelectionChanged: (s) => setState(() => _side = s.first),
          ),
          const SizedBox(height: 12),
          SegmentedButton<AssetType>(
            segments: const [
              ButtonSegment(
                  value: AssetType.stock,
                  label: Text('Stock'),
                  icon: Icon(Icons.business)),
              ButtonSegment(
                  value: AssetType.crypto,
                  label: Text('Crypto'),
                  icon: Icon(Icons.currency_bitcoin)),
            ],
            selected: {_assetType},
            onSelectionChanged: (s) => setState(() => _assetType = s.first),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _symbolCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Ticker',
              hintText: 'AAPL',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _sharesCtrl,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Shares',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _priceCtrl,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Price per share',
              prefixText: '\$ ',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Date'),
            subtitle: Text(
                '${_at.year}-${_at.month.toString().padLeft(2, '0')}-${_at.day.toString().padLeft(2, '0')}'),
            trailing: const Icon(Icons.edit_calendar),
            onTap: _pickDate,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              border: OutlineInputBorder(),
            ),
            maxLines: 2,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save),
            label: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      ),
    );
  }
}
