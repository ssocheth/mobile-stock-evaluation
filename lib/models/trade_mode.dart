/// Whether a position / transaction is being tracked as a "real" trade you
/// actually executed with a broker, or a "paper" trade you're simulating to
/// learn the strategy without risking money.
///
/// Default is paper — the safer starting point for a brand new user.
enum TradeMode {
  paper,
  real;

  static TradeMode fromString(String? raw) {
    return (raw ?? '').toLowerCase() == 'real' ? TradeMode.real : TradeMode.paper;
  }

  String get label => this == TradeMode.real ? 'Real' : 'Paper';
  String get shortLabel => this == TradeMode.real ? 'REAL' : 'PAPER';
}
