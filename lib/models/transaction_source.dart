/// Where a logged transaction came from. Lets us trace imports back to the
/// broker that produced them, and lets the UI render a small chip per row.
enum TransactionSource {
  manual,
  csvRobinhood,
  csvGeneric;

  static TransactionSource fromString(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'csv_robinhood':
      case 'csvrobinhood':
      case 'robinhood':
        return TransactionSource.csvRobinhood;
      case 'csv_generic':
      case 'csvgeneric':
      case 'csv':
        return TransactionSource.csvGeneric;
      default:
        return TransactionSource.manual;
    }
  }

  String get label {
    switch (this) {
      case TransactionSource.manual:
        return 'Manual';
      case TransactionSource.csvRobinhood:
        return 'Robinhood CSV';
      case TransactionSource.csvGeneric:
        return 'CSV';
    }
  }
}
