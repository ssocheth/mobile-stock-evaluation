import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/position.dart';
import '../models/trade_mode.dart';
import '../services/csv_importer.dart';
import '../state/app_state.dart';

/// Lets the user import a CSV broker statement (Robinhood format is auto-
/// detected). Shows a preview of parsed trades and lets them confirm before
/// writing to the portfolio.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _pasteCtrl = TextEditingController();
  CsvImportResult? _parsed;
  String? _error;
  TradeMode _mode = TradeMode.real; // imported real trades default to real
  bool _busy = false;
  String? _fileName;

  Future<void> _pickFile() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'txt'],
      );
      if (result == null) return;
      final path = result.files.single.path;
      if (path == null) {
        // On some platforms we get bytes instead of a path.
        final bytes = result.files.single.bytes;
        if (bytes != null) {
          final content = utf8.decode(bytes);
          _parseAndSet(content, fileName: result.files.single.name);
        }
        return;
      }
      final content = await File(path).readAsString();
      _parseAndSet(content, fileName: result.files.single.name);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _parsePasted() {
    final txt = _pasteCtrl.text.trim();
    if (txt.isEmpty) {
      setState(() => _error = 'Paste some CSV content first.');
      return;
    }
    _parseAndSet(txt, fileName: 'Pasted content');
  }

  void _parseAndSet(String csv, {required String fileName}) {
    try {
      final result = CsvImporter.parse(csv);
      setState(() {
        _parsed = result;
        _fileName = fileName;
        _error = result.trades.isEmpty
            ? 'No buy/sell rows found. Is this a trade history export?'
            : null;
      });
    } catch (e) {
      setState(() => _error = 'Parse error: $e');
    }
  }

  Future<void> _confirmImport() async {
    final p = _parsed;
    if (p == null || p.trades.isEmpty) return;
    setState(() => _busy = true);
    try {
      final summary = await context.read<AppState>().importTrades(
            trades: p.trades,
            mode: _mode,
            source: p.source,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Imported ${summary.buyCount} buys, ${summary.sellCount} sells '
              '(${summary.tradesClosed} round trips closed)'),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.simpleCurrency();
    final df = DateFormat('MMM d, y');
    return Scaffold(
      appBar: AppBar(title: const Text('Import broker history')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _RobinhoodGuide(),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('1. Load the CSV',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _busy ? null : _pickFile,
                          icon: const Icon(Icons.file_open_outlined),
                          label: const Text('Pick file'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text('— or paste CSV contents —',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _pasteCtrl,
                    minLines: 3,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      hintText: 'Activity Date,Process Date,...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _parsePasted,
                    icon: const Icon(Icons.content_paste_go),
                    label: const Text('Parse pasted CSV'),
                  ),
                ],
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(_error!,
                    style: TextStyle(color: Colors.red.shade800)),
              ),
            ),
          if (_parsed != null && _parsed!.trades.isNotEmpty) ...[
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('2. Preview ($_fileName)',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      'Detected: ${_parsed!.source.name}  ·  '
                      '${_parsed!.buyCount} buys, ${_parsed!.sellCount} sells',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<TradeMode>(
                      segments: const [
                        ButtonSegment(
                            value: TradeMode.real,
                            label: Text('Real'),
                            icon: Icon(Icons.account_balance)),
                        ButtonSegment(
                            value: TradeMode.paper,
                            label: Text('Paper'),
                            icon: Icon(Icons.menu_book_outlined)),
                      ],
                      selected: {_mode},
                      onSelectionChanged: (s) =>
                          setState(() => _mode = s.first),
                    ),
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 360),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: _parsed!.trades.length.clamp(0, 50),
                        itemBuilder: (ctx, i) {
                          final t = _parsed!.trades[i];
                          final isBuy = t.side == TxnSide.buy;
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              isBuy ? Icons.arrow_upward : Icons.arrow_downward,
                              size: 18,
                              color: isBuy
                                  ? Colors.green.shade700
                                  : Colors.red.shade700,
                            ),
                            title: Text(
                                '${isBuy ? 'BUY' : 'SELL'} ${t.symbol}  '
                                '${t.shares.toStringAsFixed(_dec(t.shares))} @ ${fmt.format(t.price)}'),
                            subtitle: Text(df.format(t.at)),
                          );
                        },
                      ),
                    ),
                    if (_parsed!.trades.length > 50)
                      Text(
                          '+ ${_parsed!.trades.length - 50} more not shown',
                          style: Theme.of(context).textTheme.bodySmall),
                    if (_parsed!.skippedReasons.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ExpansionTile(
                        title: Text(
                            'Skipped rows: ${_parsed!.skippedReasons.length}'),
                        children: [
                          for (final r in _parsed!.skippedReasons.take(20))
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 2),
                              child: Text('• $r',
                                  style: Theme.of(context).textTheme.bodySmall),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _busy ? null : _confirmImport,
                      icon: const Icon(Icons.cloud_upload_outlined),
                      label: Text('Import ${_parsed!.trades.length} trades'),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  int _dec(double s) => s == s.roundToDouble() ? 0 : 4;
}

class _RobinhoodGuide extends StatelessWidget {
  const _RobinhoodGuide();

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.surfaceVariant,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline,
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text('How to export from Robinhood',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              '1. Open the Robinhood app → tap the Account icon (bottom-right).\n'
              '2. Menu → Reports and statements → Reports.\n'
              '3. Tap "Generate report" → choose Account activity → set the date range → Continue.\n'
              '4. Robinhood emails you a CSV. Save it to your phone, then pick it here.\n',
            ),
            const SizedBox(height: 8),
            Text(
              'Robinhood does not expose a public API for personal accounts, so CSV import is the only reliable path. The parser auto-detects Robinhood\'s column format.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
