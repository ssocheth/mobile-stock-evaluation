// Catalogue of Claude models the user can pick from in Settings, with their
// list pricing per million tokens.
//
// IMPORTANT: prices below are public list prices at the time this project was
// built. Always confirm the live numbers in console.anthropic.com → Billing →
// Pricing before relying on the cost estimate in the UI. Output rates are
// roughly 5× input rates across the lineup.

enum ClaudeModel {
  haiku45,
  sonnet46,
  opus46;

  /// Wire ID — what the backend sends in the Anthropic API request.
  String get apiId {
    switch (this) {
      case ClaudeModel.haiku45:
        return 'claude-haiku-4-5-20251001';
      case ClaudeModel.sonnet46:
        return 'claude-sonnet-4-6';
      case ClaudeModel.opus46:
        return 'claude-opus-4-6';
    }
  }

  static ClaudeModel fromString(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'opus':
      case 'opus46':
      case 'claude-opus-4-6':
        return ClaudeModel.opus46;
      case 'sonnet':
      case 'sonnet46':
      case 'claude-sonnet-4-6':
        return ClaudeModel.sonnet46;
      case 'haiku':
      case 'haiku45':
      case 'claude-haiku-4-5-20251001':
      default:
        return ClaudeModel.haiku45;
    }
  }

  String get displayName {
    switch (this) {
      case ClaudeModel.haiku45:
        return 'Haiku 4.5';
      case ClaudeModel.sonnet46:
        return 'Sonnet 4.6';
      case ClaudeModel.opus46:
        return 'Opus 4.6';
    }
  }

  String get tagline {
    switch (this) {
      case ClaudeModel.haiku45:
        return 'Fast, cheap, surprisingly capable';
      case ClaudeModel.sonnet46:
        return 'Balanced — recommended for most users';
      case ClaudeModel.opus46:
        return 'Deepest reasoning, slowest, priciest';
    }
  }

  String get description {
    switch (this) {
      case ClaudeModel.haiku45:
        return 'Lowest cost. Good for everyday signals. May miss subtle '
            'fundamentals/technical interactions on edge cases.';
      case ClaudeModel.sonnet46:
        return 'Best price/quality. Handles conflicting signals and rich '
            'context well. The default choice if cost isn\'t an issue.';
      case ClaudeModel.opus46:
        return 'Reserve for when you really want the most rigorous analysis '
            '— usually overkill for hourly signals.';
    }
  }

  /// USD per million INPUT tokens.
  double get inputUsdPerMillion {
    switch (this) {
      case ClaudeModel.haiku45:
        return 1.0;
      case ClaudeModel.sonnet46:
        return 3.0;
      case ClaudeModel.opus46:
        return 15.0;
    }
  }

  /// USD per million OUTPUT tokens.
  double get outputUsdPerMillion {
    switch (this) {
      case ClaudeModel.haiku45:
        return 5.0;
      case ClaudeModel.sonnet46:
        return 15.0;
      case ClaudeModel.opus46:
        return 75.0;
    }
  }
}
