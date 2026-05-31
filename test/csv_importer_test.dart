import 'package:flutter_test/flutter_test.dart';
import 'package:stock_agent/models/position.dart';
import 'package:stock_agent/models/transaction_source.dart';
import 'package:stock_agent/services/csv_importer.dart';

void main() {
  group('CsvImporter – Robinhood format', () {
    const robinhoodHeader =
        'Activity Date,Process Date,Settle Date,Instrument,Description,Trans Code,Quantity,Price,Amount';

    test('detects Robinhood format and parses BUY and SELL rows', () {
      const csv = '''$robinhoodHeader
01/15/2025,01/17/2025,01/17/2025,AAPL,Apple Inc,BUY,10,\$185.00,\$1850.00
01/20/2025,01/22/2025,01/22/2025,AAPL,Apple Inc,SELL,10,\$200.00,\$2000.00
''';
      final result = CsvImporter.parse(csv);
      expect(result.source, TransactionSource.csvRobinhood);
      expect(result.trades.length, 2);
      expect(result.buyCount, 1);
      expect(result.sellCount, 1);

      final buy = result.trades.first;
      expect(buy.symbol, 'AAPL');
      expect(buy.side, TxnSide.buy);
      expect(buy.shares, 10.0);
      expect(buy.price, 185.0);
      expect(buy.at, DateTime(2025, 1, 15));

      final sell = result.trades.last;
      expect(sell.side, TxnSide.sell);
      expect(sell.price, 200.0);
    });

    test('skips non-trade trans codes (dividends, transfers)', () {
      const csv = '''$robinhoodHeader
01/15/2025,01/17/2025,01/17/2025,AAPL,Dividend,JNLS,0,\$0.00,\$1.50
01/16/2025,01/18/2025,01/18/2025,,ACH deposit,ACH,0,\$0.00,\$500.00
01/17/2025,01/19/2025,01/19/2025,TSLA,Tesla Inc,BUY,5,\$220.00,\$1100.00
''';
      final result = CsvImporter.parse(csv);
      expect(result.trades.length, 1);
      expect(result.skippedReasons.length, 2);
      expect(result.trades.first.symbol, 'TSLA');
    });

    test('handles dollar signs and commas in price fields', () {
      const csv = '''$robinhoodHeader
03/01/2025,03/03/2025,03/03/2025,NVDA,Nvidia,BUY,2,"\$1,234.56",\$2469.12
''';
      final result = CsvImporter.parse(csv);
      expect(result.trades.length, 1);
      expect(result.trades.first.price, closeTo(1234.56, 0.01));
    });

    test('sorts trades chronologically (Robinhood exports newest-first)', () {
      const csv = '''$robinhoodHeader
03/10/2025,03/12/2025,03/12/2025,AAPL,Apple Inc,SELL,5,\$195.00,\$975.00
03/01/2025,03/03/2025,03/03/2025,AAPL,Apple Inc,BUY,5,\$185.00,\$925.00
''';
      final result = CsvImporter.parse(csv);
      expect(result.trades.first.side, TxnSide.buy);
      expect(result.trades.last.side, TxnSide.sell);
    });

    test('skips rows with missing symbol or zero shares', () {
      const csv = '''$robinhoodHeader
01/15/2025,01/17/2025,01/17/2025,,Empty symbol,BUY,10,\$100.00,\$1000.00
01/16/2025,01/18/2025,01/18/2025,AAPL,Apple Inc,BUY,0,\$185.00,\$0.00
01/17/2025,01/19/2025,01/19/2025,TSLA,Good row,BUY,2,\$220.00,\$440.00
''';
      final result = CsvImporter.parse(csv);
      expect(result.trades.length, 1);
      expect(result.trades.first.symbol, 'TSLA');
    });

    test('handles fractional shares', () {
      const csv = '''$robinhoodHeader
02/01/2025,02/03/2025,02/03/2025,TSLA,Tesla,BUY,0.123456,\$220.50,\$27.18
''';
      final result = CsvImporter.parse(csv);
      expect(result.trades.first.shares, closeTo(0.123456, 0.000001));
    });

    test('computes totalValue correctly', () {
      const csv = '''$robinhoodHeader
02/01/2025,02/03/2025,02/03/2025,AAPL,Apple,BUY,10,\$150.00,\$1500.00
''';
      final result = CsvImporter.parse(csv);
      expect(result.trades.first.totalValue, closeTo(1500.0, 0.01));
    });

    test('returns empty result for empty CSV', () {
      final result = CsvImporter.parse('');
      expect(result.trades, isEmpty);
      expect(result.skippedReasons, isNotEmpty);
    });

    test('handles CRLF line endings', () {
      final csv =
          '$robinhoodHeader\r\n01/15/2025,01/17/2025,01/17/2025,AAPL,Apple,BUY,10,\$185.00,\$1850.00\r\n';
      final result = CsvImporter.parse(csv);
      expect(result.trades.length, 1);
    });

    test('normalizes symbol to uppercase', () {
      const csv = '''$robinhoodHeader
01/15/2025,01/17/2025,01/17/2025,aapl,Apple,BUY,10,\$185.00,\$1850.00
''';
      final result = CsvImporter.parse(csv);
      expect(result.trades.first.symbol, 'AAPL');
    });
  });

  group('CsvImporter – generic format', () {
    test('parses generic format with standard column names', () {
      const csv = '''date,symbol,side,quantity,price
2025-01-15,AAPL,BUY,10,185.00
2025-01-20,AAPL,SELL,10,200.00
''';
      final result = CsvImporter.parse(csv);
      expect(result.source, TransactionSource.csvGeneric);
      expect(result.trades.length, 2);
      expect(result.trades.first.symbol, 'AAPL');
      expect(result.trades.first.side, TxnSide.buy);
    });

    test('accepts alternate column names (ticker, action, shares)', () {
      const csv = '''ticker,action,shares,price,date
TSLA,Buy,5,220.00,2025-02-01
TSLA,Sell,5,250.00,2025-03-01
''';
      final result = CsvImporter.parse(csv);
      expect(result.trades.length, 2);
      expect(result.trades.first.symbol, 'TSLA');
    });

    test('skips rows with unknown side', () {
      const csv = '''date,symbol,side,quantity,price
2025-01-15,AAPL,DIVIDEND,10,185.00
2025-01-16,TSLA,BUY,5,220.00
''';
      final result = CsvImporter.parse(csv);
      expect(result.trades.length, 1);
      expect(result.skippedReasons.length, 1);
    });

    test('handles ISO date format', () {
      const csv = '''date,symbol,side,quantity,price
2025-06-15,MSFT,BUY,3,420.00
''';
      final result = CsvImporter.parse(csv);
      expect(result.trades.first.at, DateTime(2025, 6, 15));
    });

    test('handles M/D/YYYY date format', () {
      const csv = '''date,symbol,side,quantity,price
6/15/2025,MSFT,BUY,3,420.00
''';
      final result = CsvImporter.parse(csv);
      expect(result.trades.first.at, DateTime(2025, 6, 15));
    });
  });

  group('CsvImporter – quoted fields', () {
    test('handles commas inside quoted fields', () {
      const csv =
          'Activity Date,Process Date,Settle Date,Instrument,Description,Trans Code,Quantity,Price,Amount\n'
          '01/15/2025,01/17/2025,01/17/2025,AAPL,"Apple, Inc.",BUY,10,\$185.00,\$1850.00\n';
      final result = CsvImporter.parse(csv);
      expect(result.trades.length, 1);
      expect(result.trades.first.note, 'Apple, Inc.');
    });

    test('handles escaped double-quotes inside quoted fields', () {
      const csv =
          'Activity Date,Process Date,Settle Date,Instrument,Description,Trans Code,Quantity,Price,Amount\n'
          '01/15/2025,01/17/2025,01/17/2025,AAPL,"He said ""buy""",BUY,10,\$185.00,\$1850.00\n';
      final result = CsvImporter.parse(csv);
      expect(result.trades.length, 1);
    });
  });

  group('CsvImporter – AssetType detection', () {
    test('guesses crypto for known crypto tickers', () {
      const csv = '''date,symbol,side,quantity,price
2025-01-15,BTC,BUY,0.5,50000.00
''';
      final result = CsvImporter.parse(csv);
      expect(result.trades.first.assetType.name, 'crypto');
    });

    test('guesses stock for unknown tickers', () {
      const csv = '''date,symbol,side,quantity,price
2025-01-15,AAPL,BUY,10,185.00
''';
      final result = CsvImporter.parse(csv);
      expect(result.trades.first.assetType.name, 'stock');
    });
  });
}
