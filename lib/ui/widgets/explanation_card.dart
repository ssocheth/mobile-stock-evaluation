import 'package:flutter/material.dart';

import '../../models/signal_explanation.dart';
import '../../models/stock_signal.dart';
import '../theme.dart';

/// The "why this recommendation" card. First thing you see when you open a
/// suggested stock. Falls back to the thesis paragraph if the structured
/// explanation isn't available (older cached signals).
class ExplanationCard extends StatelessWidget {
  const ExplanationCard({super.key, required this.signal});
  final StockSignal signal;

  @override
  Widget build(BuildContext context) {
    final color = SignalColors.forSignal(signal.signal, context);
    final exp = signal.explanation;

    if (exp == null || exp.isEmpty) {
      // Fall back gracefully: show the thesis paragraph as a single block.
      if (signal.thesis.isEmpty) return const SizedBox.shrink();
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _verdictRow(context, color, 'Why ${signal.signal.label.toLowerCase()}?'),
              const SizedBox(height: 12),
              Text(signal.thesis,
                  style: const TextStyle(height: 1.4, fontSize: 15)),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _verdictRow(
              context,
              color,
              exp.headline.isEmpty
                  ? 'Why ${signal.signal.label.toLowerCase()}?'
                  : exp.headline,
            ),
            if (exp.summary.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(exp.summary,
                  style: const TextStyle(height: 1.45, fontSize: 15)),
            ],
            if (exp.primaryReasons.isNotEmpty) ...[
              const SizedBox(height: 16),
              _SectionLabel(label: 'Why', icon: Icons.check_circle_outline),
              const SizedBox(height: 8),
              for (final r in exp.primaryReasons)
                _ReasonTile(reason: r, accent: color),
            ],
            if (exp.conflictingSignals.isNotEmpty) ...[
              const SizedBox(height: 16),
              _SectionLabel(
                  label: 'Against this view',
                  icon: Icons.compare_arrows,
                  color: Colors.orange.shade800),
              const SizedBox(height: 6),
              for (final c in exp.conflictingSignals)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          size: 16, color: Colors.orange.shade800),
                      const SizedBox(width: 8),
                      Expanded(child: Text(c)),
                    ],
                  ),
                ),
            ],
            if (exp.actionPlan.isNotEmpty) ...[
              const SizedBox(height: 16),
              _SectionLabel(
                  label: 'How to act on this',
                  icon: Icons.list_alt,
                  color: color),
              const SizedBox(height: 8),
              for (int i = 0; i < exp.actionPlan.length; i++)
                _StepRow(stepNumber: i + 1, text: exp.actionPlan[i], accent: color),
            ],
            if (exp.invalidationCriteria != null &&
                exp.invalidationCriteria!.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: Colors.red.withOpacity(0.25), width: 1),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.block, size: 18, color: Colors.red),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'What would make this call wrong',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(exp.invalidationCriteria!),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (exp.whatToWatch.isNotEmpty) ...[
              const SizedBox(height: 16),
              _SectionLabel(
                  label: 'What to watch next',
                  icon: Icons.visibility_outlined),
              const SizedBox(height: 6),
              for (final w in exp.whatToWatch)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• '),
                      Expanded(child: Text(w)),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _verdictRow(BuildContext context, Color color, String headline) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                signal.signal.label.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text('${(signal.confidence * 100).round()}% confidence',
                style: Theme.of(context).textTheme.bodySmall),
            const Spacer(),
            Text(signal.timeHorizon,
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          headline,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label, required this.icon, this.color});
  final String label;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Text(label.toUpperCase(),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 12,
              letterSpacing: 0.8,
            )),
      ],
    );
  }
}

class _ReasonTile extends StatelessWidget {
  const _ReasonTile({required this.reason, required this.accent});
  final ExplanationReason reason;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    Color weightColor;
    switch (reason.weight) {
      case ReasonWeight.high:
        weightColor = accent;
        break;
      case ReasonWeight.medium:
        weightColor = accent.withOpacity(0.6);
        break;
      case ReasonWeight.low:
        weightColor = Theme.of(context).disabledColor;
        break;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 4, right: 10),
            width: 4,
            height: 36,
            decoration: BoxDecoration(
              color: weightColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        reason.title,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ),
                    if (reason.weight != ReasonWeight.medium)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: weightColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          reason.weight.label,
                          style: TextStyle(
                            color: weightColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                  ],
                ),
                if (reason.detail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(reason.detail,
                      style: Theme.of(context).textTheme.bodyMedium),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow(
      {required this.stepNumber, required this.text, required this.accent});
  final int stepNumber;
  final String text;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 2),
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: accent,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              '$stepNumber',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
        ],
      ),
    );
  }
}
