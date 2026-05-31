import '../models/claude_model.dart';

/// Computes a realistic monthly bill estimate for a given configuration.
/// Pure functions — no Flutter, no platform calls — so this is easy to test
/// and reuse from the Settings UI's live preview.
class CostEstimator {
  /// Typical input tokens per Claude call:
  ///   ~1,400 system prompt + ~1,500 user payload (quote + fundamentals +
  ///   technical indicators + 8 news headlines + position) ≈ 3,000 tokens.
  static const int avgInputTokens = 3000;

  /// Typical output tokens per call: the structured response (thesis,
  /// explanation block with primaryReasons + actionPlan + conflicts +
  /// invalidationCriteria, factorScores, drivers, hypeFactors, risks,
  /// positionAdvice). ≈ 1,000 tokens.
  static const int avgOutputTokens = 1000;

  /// Expected refreshes per month for the smart market-aware schedule
  /// (~8 calls/weekday + ~6 calls/weekend day) averaged over a month.
  static const int smartScheduleRefreshesPerMonth = 225;

  /// USD cost of one Claude /analyze call for one symbol on [model].
  static double costPerCall(ClaudeModel model) {
    final inputCost = avgInputTokens * model.inputUsdPerMillion / 1000000;
    final outputCost = avgOutputTokens * model.outputUsdPerMillion / 1000000;
    return inputCost + outputCost;
  }

  /// Estimated monthly bill in USD given a watchlist size and a refresh
  /// cadence. Each refresh calls Claude once per symbol.
  static double monthlyEstimate({
    required ClaudeModel model,
    required int symbolCount,
    required int refreshesPerMonth,
  }) {
    return costPerCall(model) * symbolCount * refreshesPerMonth;
  }

  /// Convenience: smart schedule + watchlist size.
  static double smartMonthlyEstimate({
    required ClaudeModel model,
    required int symbolCount,
  }) =>
      monthlyEstimate(
        model: model,
        symbolCount: symbolCount,
        refreshesPerMonth: smartScheduleRefreshesPerMonth,
      );

  /// For the manual "every N hours" mode.
  static int manualRefreshesPerMonth(int hours) {
    final hoursClamped = hours < 1 ? 1 : hours;
    return ((24 * 30) / hoursClamped).round();
  }

  /// Format a USD amount as e.g. "$9.27/mo" — keeps small bills readable.
  static String formatMonthly(double usd) {
    if (usd < 1) return '\$${usd.toStringAsFixed(2)}/mo';
    if (usd < 10) return '\$${usd.toStringAsFixed(2)}/mo';
    if (usd < 100) return '\$${usd.toStringAsFixed(1)}/mo';
    return '\$${usd.toStringAsFixed(0)}/mo';
  }
}
