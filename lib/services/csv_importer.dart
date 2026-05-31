import '../models/asset_type.dart';
import '../models/position.dart';
import '../models/trade_mode.dart';
import '../models/transaction_source.dart';

/// Outcome of parsing a CSV: a list of parsed trades + any rows we skipped
/// with a reason ("dividend, ignored", "unsupported transaction type", etc.).
class CsvImportResult {
  final List<ParsedTrade> trades;
  final List<String> skippedReasons;
  final TransactionSource source;

  const CsvImportResult({
    required this.trades,
    required this.skippedReasons,
    required this.source,
  });

  int get buyCount => trades.where((t) => t.side == TxnSide.buy).length;
  int get sellCount => trades.where((t) => t.side == TxnSide.sell).length;
}

/// One parsed row, normalized into the shape our portfolio uses.
class ParsedTrade {
  final String symbol;
  final AssetType assetType;
  final TxnSide side;
  final double shares;
  final double price;
  final DateTime at;
  final String? note;

  const ParsedTrade({
    required this.symbol,
    required this.assetType,
    required this.side,
    required this.shares,
    required this.price,
    required this.at,
    this.note,
  });

  double get totalValue => shares * price;
}

/// CSV parser that handles Robinhood's "Account Activity" export and a
/// reasonably-flexible generic format.
///
/// Robinhood export columns (current as of 2025):
///   Activity Date, Process Date, Settle Date, Instrument, Description,
///   Trans Code, Quantity, Price, Amount
///
/// Generic format columns (case-insensitive, any of these works):
///   symbol|ticker, side|action|trans code, quantity|shares, price,
///   date|at|activity date
class CsvImporter {
  /// Parse a CSV blob. Auto-detects Robinhood vs generic.
  static CsvImportResult parse(String csv) {
    final rows = _splitRows(csv);
    if (rows.isEmpty) {
      return const CsvImportResult(
        trades: [],
        skippedReasons: ['Empty CSV'],
        source: TransactionSource.csvGeneric,
      );
    }
    final headers =
        rows.first.map((s) => s.trim().toLowerCase()).toList(growable: false);
    final body = rows.skip(1).toList();

    final isRobinhood = headers.contains('trans code') &&
        headers.contains('instrument') &&
        headers.contains('quantity');

    return isRobinhood
        ? _parseRobinhood(headers, body)
        : _parseGeneric(headers, body);
  }

  // ---------- Robinhood ----------

  static CsvImportResult _parseRobinhood(
      List<String> headers, List<List<String>> body) {
    final idxActivityDate = headers.indexOf('activity date');
    final idxInstrument = headers.indexOf('instrument');
    final idxTransCode = headers.indexOf('trans code');
    final idxQty = headers.indexOf('quantity');
    final idxPrice = headers.indexOf('price');
    final idxDesc = headers.indexOf('description');

    final trades = <ParsedTrade>[];
    final skipped = <String>[];

    for (final row in body) {
      if (row.every((c) => c.trim().isEmpty)) continue;
      final code = _cell(row, idxTransCode).toUpperCase();
      if (code != 'BUY' && code != 'SELL') {
        skipped.add('${_cell(row, idxInstrument)}: $code (non-trade)');
        continue;
      }
      final symbol = _cell(row, idxInstrument).toUpperCase();
      final shares = _parseDouble(_cell(row, idxQty));
      final price = _parseDouble(_cleanPrice(_cell(row, idxPrice)));
      final date = _parseDate(_cell(row, idxActivityDate));
      if (symbol.isEmpty || shares <= 0 || price <= 0 || date == null) {
        skipped.add('row missing data: ${row.join(',')}');
        continue;
      }
      trades.add(ParsedTrade(
        symbol: symbol,
        assetType: AssetType.guessFromTicker(symbol),
        side: code == 'BUY' ? TxnSide.buy : TxnSide.sell,
        shares: shares,
        price: price,
        at: date,
        note: idxDesc >= 0 ? _cell(row, idxDesc) : null,
      ));
    }
    // Robinhood exports newest first; reverse to chronological so realized
    // P/L stays consistent on import.
    trades.sort((a, b) => a.at.compareTo(b.at));
    return CsvImportResult(
      trades: trades,
      skippedReasons: skipped,
      source: TransactionSource.csvRobinhood,
    );
  }

  // ---------- Generic ----------

  static CsvImportResult _parseGeneric(
      List<String> headers, List<List<String>> body) {
    int idxOf(List<String> names) {
      for (final n in names) {
        final i = headers.indexOf(n);
        if (i >= 0) return i;
      }
      return -1;
    }

    final idxSymbol = idxOf(['symbol', 'ticker', 'instrument']);
    final idxSide = idxOf(['side', 'action', 'type', 'trans code']);
    final idxQty = idxOf(['quantity', 'shares', 'qty']);
    final idxPrice = idxOf(['price', 'avg price', 'price per share']);
    final idxDate = idxOf(['date', 'at', 'activity date', 'transaction date']);

    final trades = <ParsedTrade>[];
    final skipped = <String>[];

    for (final row in body) {
      if (row.every((c) => c.trim().isEmpty)) continue;
      final sideRaw = _cell(row, idxSide).toUpperCase().trim();
      TxnSide? side;
      if (sideRaw.startsWith('B')) side = TxnSide.buy;
      if (sideRaw.startsWith('S')) side = TxnSide.sell;
      if (side == null) {
        skipped.add('row with unknown side "$sideRaw"');
        continue;
      }
      final symbol = _cell(row, idxSymbol).toUpperCase();
      final shares = _parseDouble(_cell(row, idxQty));
      final price = _parseDouble(_cleanPrice(_cell(row, idxPrice)));
      final date = _parseDate(_cell(row, idxDate));
      if (symbol.isEmpty || shares <= 0 || price <= 0 || date == null) {
        skipped.add('row missing data: ${row.join(',')}');
        continue;
      }
      trades.add(ParsedTrade(
        symbol: symbol,
        assetType: AssetType.guessFromTicker(symbol),
        side: side,
        shares: shares,
        price: price,
        at: date,
      ));
    }
    trades.sort((a, b) => a.at.compareTo(b.at));
    return CsvImportResult(
      trades: trades,
      skippedReasons: skipped,
      source: TransactionSource.csvGeneric,
    );
  }

  // ---------- Helpers ----------

  static String _cell(List<String> row, int i) =>
      (i < 0 || i >= row.length) ? '' : row[i].trim();

  static double _parseDouble(String s) {
    if (s.isEmpty) return 0;
    final cleaned = s.replaceAll(',', '').replaceAll('"', '');
    return double.tryParse(cleaned) ?? 0;
  }

  static String _cleanPrice(String s) =>
      s.replaceAll('\$', '').replaceAll(',', '').trim();

  /// Parse common date formats: M/D/YYYY, MM/DD/YYYY, YYYY-MM-DD.
  static DateTime? _parseDate(String s) {
    if (s.isEmpty) return null;
    final clean = s.trim();
    // ISO
    final iso = DateTime.tryParse(clean);
    if (iso != null) return iso;
    // M/D/YYYY
    final slash = clean.split('/');
    if (slash.length == 3) {
      final m = int.tryParse(slash[0]);
      final d = int.tryParse(slash[1]);
      var y = int.tryParse(slash[2]);
      if (m != null && d != null && y != null) {
        if (y < 100) y += 2000;
        return DateTime(y, m, d);
      }
    }
    return null;
  }

  /// Simple-but-robust CSV row splitter that handles quoted fields and commas
  /// inside quotes. Not RFC4180-perfect, but enough for broker exports.
  static List<List<String>> _splitRows(String csv) {
    final out = <List<String>>[];
    var row = <String>[];
    final buf = StringBuffer();
    bool inQuotes = false;
    for (int i = 0; i < csv.length; i++) {
      final c = csv[i];
      if (c == '"') {
        if (inQuotes && i + 1 < csv.length && csv[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (c == ',' && !inQuotes) {
        row.add(buf.toString());
        buf.clear();
      } else if ((c == '\n' || c == '\r') && !inQuotes) {
        if (buf.isNotEmpty || row.isNotEmpty) {
          row.add(buf.toString());
          buf.clear();
          out.add(row);
          row = <String>[];
        }
        if (c == '\r' && i + 1 < csv.length && csv[i + 1] == '\n') i++;
      } else {
        buf.write(c);
      }
    }
    if (buf.isNotEmpty || row.isNotEmpty) {
      row.add(buf.toString());
      out.add(row);
    }
    return out;
  }
}
