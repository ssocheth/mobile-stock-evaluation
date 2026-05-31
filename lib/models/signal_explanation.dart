// Structured "why this recommendation" payload from Claude.
// Surfaced as the first card on the Signal Detail screen so the user sees
// a real explanation the moment they tap a suggestion.

class ExplanationReason {
  final String title;
  final String detail;
  final ReasonWeight weight;

  const ExplanationReason({
    required this.title,
    required this.detail,
    this.weight = ReasonWeight.medium,
  });

  factory ExplanationReason.fromJson(Map<String, dynamic> j) =>
      ExplanationReason(
        title: j['title']?.toString() ?? '',
        detail: j['detail']?.toString() ?? '',
        weight: ReasonWeight.fromString(j['weight']?.toString()),
      );

  Map<String, dynamic> toJson() => {
        'title': title,
        'detail': detail,
        'weight': weight.name,
      };
}

enum ReasonWeight {
  high,
  medium,
  low;

  static ReasonWeight fromString(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'high':
        return ReasonWeight.high;
      case 'low':
        return ReasonWeight.low;
      default:
        return ReasonWeight.medium;
    }
  }

  String get label {
    switch (this) {
      case ReasonWeight.high:
        return 'High';
      case ReasonWeight.medium:
        return 'Medium';
      case ReasonWeight.low:
        return 'Low';
    }
  }
}

class SignalExplanation {
  final String headline;
  final String summary;
  final List<ExplanationReason> primaryReasons;
  final List<String> conflictingSignals;
  final String? invalidationCriteria;
  final List<String> actionPlan;
  final List<String> whatToWatch;

  const SignalExplanation({
    required this.headline,
    required this.summary,
    required this.primaryReasons,
    required this.conflictingSignals,
    required this.actionPlan,
    required this.whatToWatch,
    this.invalidationCriteria,
  });

  bool get isEmpty =>
      headline.isEmpty &&
      summary.isEmpty &&
      primaryReasons.isEmpty &&
      conflictingSignals.isEmpty &&
      (invalidationCriteria == null || invalidationCriteria!.isEmpty) &&
      actionPlan.isEmpty &&
      whatToWatch.isEmpty;

  factory SignalExplanation.fromJson(Map<String, dynamic> j) =>
      SignalExplanation(
        headline: j['headline']?.toString() ?? '',
        summary: j['summary']?.toString() ?? '',
        primaryReasons: ((j['primaryReasons'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ExplanationReason.fromJson)
            .toList(),
        conflictingSignals: ((j['conflictingSignals'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        invalidationCriteria: j['invalidationCriteria']?.toString(),
        actionPlan: ((j['actionPlan'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        whatToWatch: ((j['whatToWatch'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'headline': headline,
        'summary': summary,
        'primaryReasons': primaryReasons.map((r) => r.toJson()).toList(),
        'conflictingSignals': conflictingSignals,
        'invalidationCriteria': invalidationCriteria,
        'actionPlan': actionPlan,
        'whatToWatch': whatToWatch,
      };
}
