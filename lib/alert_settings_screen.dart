import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'alert_monitor.dart';
import 'alerts.dart';
import 'metrics_poller.dart';
import 'ssh_connection.dart';
import 'theme.dart';
import 'ui.dart';

const _sustainOptions = [
  Duration.zero,
  Duration(seconds: 30),
  Duration(minutes: 1),
  Duration(minutes: 2),
  Duration(minutes: 5),
  Duration(minutes: 10),
  Duration(minutes: 15),
];

class AlertSettingsScreen extends StatefulWidget {
  const AlertSettingsScreen({super.key, required this.connection});

  final SshConnection connection;

  @override
  State<AlertSettingsScreen> createState() => _AlertSettingsScreenState();
}

class _AlertSettingsScreenState extends State<AlertSettingsScreen> {
  late final AlertSettings _draft = widget.connection.alertSettings.copy();

  bool get _dirty => !_draft.sameAs(widget.connection.alertSettings);

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  void _save() {
    widget.connection.alertSettings.applyFrom(_draft);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Alert settings saved')));
    Navigator.of(context).pop();
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard changes?'),
        content:
            const Text('Your changes to the alert settings are not saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final settings = _draft;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => PopScope(
        canPop: !_dirty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _confirmDiscard();
        },
        child: Scaffold(
          body: Column(
            children: [
              TopBar(
                title: 'Alerts',
                subtitle: Text(widget.connection.title, style: AppText.mono11),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.restore,
                        size: 20, color: AppColors.textSecondary),
                    tooltip: 'Reset to defaults',
                    onPressed: settings.reset,
                  ),
                  TextButton(
                    onPressed: _dirty ? _save : null,
                    child: const Text('Save'),
                  ),
                ],
              ),
              Expanded(child: _buildList(settings)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildList(AlertSettings settings) => ListView(
        padding: const EdgeInsets.only(bottom: 34),
        children: [
          _header('Connection'),
          DecoratedBox(
            decoration: topBorder,
            child: Column(
              children: [
                for (final rule in eventRules)
                  SettingRow(
                    title: rule.label,
                    caption: rule.description,
                    value: settings[rule.kind].enabled,
                    onChanged: (v) => settings.update(rule.kind, enabled: v),
                  ),
              ],
            ),
          ),
          _header('Metrics'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              'Checked every ${MetricsPoller.backgroundInterval.inSeconds} s '
              'in the background and every '
              '${MetricsPoller.visibleInterval.inSeconds} s while the '
              'Metrics tab is open. Paused while the app is in the background.',
              style: AppText.caption,
            ),
          ),
          DecoratedBox(
            decoration: topBorder,
            child: Column(
              children: [
                for (final rule in metricRules)
                  _MetricRuleTile(spec: rule, settings: settings),
              ],
            ),
          ),
        ],
      );

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 8),
        child: Text(text, style: AppText.section),
      );
}

class _MetricRuleTile extends StatelessWidget {
  const _MetricRuleTile({required this.spec, required this.settings});

  final MetricRuleSpec spec;
  final AlertSettings settings;

  @override
  Widget build(BuildContext context) {
    final config = settings[spec.kind];
    final threshold = config.threshold!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingRow(
          title: spec.label,
          caption: spec.description,
          value: config.enabled,
          onChanged: (v) => settings.update(spec.kind, enabled: v),
        ),
        if (config.enabled)
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const SizedBox(
                        width: 80,
                        child: Text('Threshold', style: AppText.fieldLabel)),
                    Expanded(
                      child: Slider(
                        value: threshold,
                        min: spec.min,
                        max: spec.max,
                        divisions: ((spec.max - spec.min) / spec.step).round(),
                        label: spec.format(threshold),
                        onChanged: (v) =>
                            settings.update(spec.kind, threshold: v),
                      ),
                    ),
                    _ThresholdField(
                      spec: spec,
                      value: threshold,
                      onChanged: (v) =>
                          settings.update(spec.kind, threshold: v),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const SizedBox(
                        width: 80,
                        child: Text('Lasting', style: AppText.fieldLabel)),
                    Expanded(
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<Duration>(
                            value: config.sustain,
                            isExpanded: true,
                            dropdownColor: AppColors.surfaceRaised,
                            borderRadius: BorderRadius.circular(10),
                            style: AppText.body,
                            iconEnabledColor: AppColors.textSecondary,
                            items: [
                              for (final d in _sustainOptions)
                                DropdownMenuItem(
                                  value: d,
                                  child: Text(d == Duration.zero
                                      ? 'Immediately'
                                      : 'At least ${formatSustain(d)}'),
                                ),
                            ],
                            onChanged: (d) =>
                                settings.update(spec.kind, sustain: d),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ThresholdField extends StatefulWidget {
  const _ThresholdField({
    required this.spec,
    required this.value,
    required this.onChanged,
  });

  final MetricRuleSpec spec;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<_ThresholdField> createState() => _ThresholdFieldState();
}

class _ThresholdFieldState extends State<_ThresholdField> {
  late final _controller = TextEditingController(text: _text(widget.value));
  final _focus = FocusNode();
  bool _invalid = false;

  MetricRuleSpec get _spec => widget.spec;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(_ThresholdField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && _parse(_controller.text) != widget.value) {
      _controller.text = _text(widget.value);
      _invalid = false;
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChange);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  static String _text(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  static double? _parse(String s) =>
      double.tryParse(s.trim().replaceAll(',', '.'));

  bool _inRange(double v) => v >= _spec.min && v <= _spec.max;

  void _onChanged(String text) {
    final v = _parse(text);
    final valid = v != null && _inRange(v);
    if (valid) widget.onChanged(v);
    if (valid == _invalid) setState(() => _invalid = !valid);
  }

  void _onFocusChange() {
    if (_focus.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _commit();
    });
  }

  void _commit() {
    final v = _parse(_controller.text);
    final committed =
        v == null ? widget.value : v.clamp(_spec.min, _spec.max).toDouble();
    if (committed != widget.value) widget.onChanged(committed);
    _controller.text = _text(committed);
    setState(() => _invalid = false);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 104,
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        textAlign: TextAlign.right,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
        ],
        decoration: InputDecoration(
          isDense: true,
          suffixText: _spec.unit,
          errorText:
              _invalid ? '${_text(_spec.min)}–${_text(_spec.max)}' : null,
        ),
        onChanged: _onChanged,
        onSubmitted: (_) => _commit(),
      ),
    );
  }
}
