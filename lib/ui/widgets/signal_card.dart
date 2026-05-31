import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/asset_type.dart';
import '../../models/stock_signal.dart';
import '../theme.dart';

class SignalCard extends StatelessWidget {
  const SignalCard({super.key, required this.signal, required this.onTap});

  final StockSignal signal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = SignalColors.forSignal(signal.signal, context);
    final priceFmt = NumberFormat.simpleCurrency();
    final pctFmt = NumberFormat('+0.00;-0.00');

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(signal.symbol,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.bold)),
                            const SizedBox(width: 6),
                            if (signal.assetType == AssetType.crypto)
                              const _MiniBadge(
                                  label: 'CRYPTO', color: Color(0xFFEB8B1F)),
                          ],
                        ),
                        if (signal.companyName != null)
                          Text(signal.companyName!,
                              style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (signal.quote != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(priceFmt.format(signal.quote!.price),
                            style: Theme.of(context).textTheme.titleMedium),
                        Text(
                          '${pctFmt.format(signal.quote!.changePercent)}%',
                          style: TextStyle(
                            color: signal.quote!.changePercent >= 0
                                ? Colors.green.shade700
                                : Colors.red.shade700,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (signal.error != null)
                Text('Error: ${signal.error}',
                    style: TextStyle(color: Colors.red.shade700))
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        signal.signal.label,
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text('${(signal.confidence * 100).round()}% conf',
                        style: Theme.of(context).textTheme.bodySmall),
                    if (signal.riskTier != RiskTier.unknown)
                      _RiskChip(tier: signal.riskTier),
                    Text(signal.timeHorizon,
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              if (signal.thesis.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  signal.thesis,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color.withOpacity(0.15),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color),
        ),
        child: Text(label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            )),
      );
}

class _RiskChip extends StatelessWidget {
  const _RiskChip({required this.tier});
  final RiskTier tier;

  @override
  Widget build(BuildContext context) {
    Color color;
    IconData icon;
    switch (tier) {
      case RiskTier.safeLongTerm:
        color = const Color(0xFF2563EB);
        icon = Icons.shield_outlined;
        break;
      case RiskTier.moderate:
        color = const Color(0xFF7C5BCF);
        icon = Icons.balance;
        break;
      case RiskTier.hypeHighRisk:
        color = const Color(0xFFE0763A);
        icon = Icons.local_fire_department;
        break;
      case RiskTier.unknown:
        color = Theme.of(context).disabledColor;
        icon = Icons.help_outline;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(tier.label,
              style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
