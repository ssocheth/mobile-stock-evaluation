import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/claude_model.dart';
import '../services/background_task.dart';
import '../services/cost_estimator.dart';
import '../services/schedule_policy.dart';
import '../state/app_state.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _backendCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();
  double _minConf = 0.65;
  int _refreshHours = 1;
  bool _useSmart = true;
  ClaudeModel _model = ClaudeModel.haiku45;
  DateTime? _lastRun;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = context.read<AppState>().settings;
    _backendCtrl.text = await settings.backendUrl();
    _tokenCtrl.text = await settings.appToken();
    _minConf = await settings.notifyMinConfidence();
    _refreshHours = await settings.refreshHours();
    _useSmart = await settings.useSmartSchedule();
    _model = await settings.claudeModel();
    _lastRun = await settings.lastRunAt();
    setState(() => _loaded = true);
  }

  Future<void> _save() async {
    final settings = context.read<AppState>().settings;
    await settings.setBackendUrl(_backendCtrl.text.trim());
    await settings.setAppToken(_tokenCtrl.text.trim());
    await settings.setNotifyMinConfidence(_minConf);
    await settings.setRefreshHours(_refreshHours);
    await settings.setUseSmartSchedule(_useSmart);
    await settings.setClaudeModel(_model);
    await BackgroundTaskManager().scheduleSmartTicker();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Saved')),
    );
  }

  int get _refreshesPerMonth => _useSmart
      ? CostEstimator.smartScheduleRefreshesPerMonth
      : CostEstimator.manualRefreshesPerMonth(_refreshHours);

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(
          body: Center(child: CircularProgressIndicator()));
    }
    final app = context.watch<AppState>();
    final symbolCount = app.items.isEmpty ? 5 : app.items.length;
    final policyText = SchedulePolicy.describe(DateTime.now());
    final lastRunText = _lastRun == null
        ? 'never'
        : DateFormat.yMMMd().add_jm().format(_lastRun!);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ---- Backend ----
          Text('Backend',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: _backendCtrl,
            decoration: const InputDecoration(
              labelText: 'Backend URL',
              hintText: 'http://10.0.2.2:8787',
              border: OutlineInputBorder(),
            ),
            keyboardType: TextInputType.url,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _tokenCtrl,
            decoration: const InputDecoration(
              labelText: 'App token (optional)',
              border: OutlineInputBorder(),
            ),
            obscureText: true,
          ),

          // ---- Schedule ----
          const SizedBox(height: 24),
          Text('Refresh schedule',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: SwitchListTile(
              value: _useSmart,
              onChanged: (v) => setState(() => _useSmart = v),
              title: const Text('Use smart market-aware schedule'),
              subtitle: const Text(
                'Every 90 min in market hours · every 3h when closed · '
                'one final pass at 10 PM ET.',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceVariant,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.schedule,
                        size: 18,
                        color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 6),
                    const Text('Today',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(policyText),
                const SizedBox(height: 8),
                Text('Last refresh: $lastRunText',
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          if (!_useSmart) ...[
            const SizedBox(height: 16),
            Text('Manual fallback',
                style: Theme.of(context).textTheme.bodyMedium),
            DropdownButton<int>(
              value: _refreshHours,
              isExpanded: true,
              items: const [1, 2, 4, 6, 12, 24]
                  .map((h) => DropdownMenuItem(
                        value: h,
                        child: Text(h == 1 ? 'Every hour' : 'Every $h hours'),
                      ))
                  .toList(),
              onChanged: (v) => setState(() => _refreshHours = v ?? 1),
            ),
          ],

          // ---- Claude model + cost ----
          const SizedBox(height: 24),
          Text('AI model & estimated cost',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Watchlist: $symbolCount symbol${symbolCount == 1 ? '' : 's'}  ·  '
            '$_refreshesPerMonth refreshes/month',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (final m in ClaudeModel.values)
            _ModelCard(
              model: m,
              selected: _model == m,
              monthlyEstimateUsd: CostEstimator.monthlyEstimate(
                model: m,
                symbolCount: symbolCount,
                refreshesPerMonth: _refreshesPerMonth,
              ),
              onTap: () => setState(() => _model = m),
            ),
          const SizedBox(height: 6),
          Text(
            'Estimates assume ~3,000 input + ~1,000 output tokens per call. '
            'Actual prices live on console.anthropic.com — confirm there.',
            style: Theme.of(context).textTheme.bodySmall,
          ),

          // ---- Notifications ----
          const SizedBox(height: 24),
          Text(
            'Notify only when confidence ≥ ${(_minConf * 100).round()}%',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Slider(
            value: _minConf,
            min: 0.3,
            max: 0.95,
            divisions: 13,
            label: '${(_minConf * 100).round()}%',
            onChanged: (v) => setState(() => _minConf = v),
          ),

          // ---- Save + disclaimer ----
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('Save'),
          ),
          const SizedBox(height: 32),
          const _Disclaimer(),
        ],
      ),
    );
  }
}

class _ModelCard extends StatelessWidget {
  const _ModelCard({
    required this.model,
    required this.selected,
    required this.monthlyEstimateUsd,
    required this.onTap,
  });

  final ClaudeModel model;
  final bool selected;
  final double monthlyEstimateUsd;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final color =
        selected ? accent : Theme.of(context).colorScheme.outlineVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: color, width: selected ? 2 : 1),
            borderRadius: BorderRadius.circular(12),
            color: selected
                ? accent.withOpacity(0.06)
                : Colors.transparent,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected ? accent : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            model.displayName,
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                        Text(
                          CostEstimator.formatMonthly(monthlyEstimateUsd),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: _priceColor(monthlyEstimateUsd, context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      model.tagline,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: accent,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(model.description,
                        style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 6),
                    Text(
                      '\$${model.inputUsdPerMillion.toStringAsFixed(0)} / M input  ·  '
                      '\$${model.outputUsdPerMillion.toStringAsFixed(0)} / M output',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withOpacity(0.55),
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _priceColor(double usd, BuildContext context) {
    if (usd < 10) return Colors.green.shade700;
    if (usd < 30) return Colors.amber.shade800;
    if (usd < 60) return Colors.orange.shade800;
    return Colors.red.shade700;
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Not financial advice',
              style: TextStyle(fontWeight: FontWeight.bold)),
          SizedBox(height: 8),
          Text(
            'Stock Agent uses AI to summarize public market data and news. '
            'AI can be wrong, news can be misleading, and "hype" signals are unreliable. '
            'Treat every recommendation as a starting point for your own research, never as an instruction to trade.',
          ),
        ],
      ),
    );
  }
}
