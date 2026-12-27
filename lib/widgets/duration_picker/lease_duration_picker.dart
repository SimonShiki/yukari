import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../choice_group/choice_group.dart';

enum _DurationPreset { h1, h24, d7, custom }

enum _DurationUnit { minutes, hours, days }

const _maxCustomDays = 3650;

/// Reusable lease/validity duration selector with 1h / 24h / 7d presets and a
/// validated custom amount + unit input (capped at 3650 days).
class LeaseDurationPicker extends StatefulWidget {
  const LeaseDurationPicker({
    super.key,
    required this.onChanged,
    required this.label1h,
    required this.label24h,
    required this.label7d,
    this.title,
    this.initialDuration = const Duration(hours: 24),
  });

  final ValueChanged<Duration?> onChanged;
  final String label1h;
  final String label24h;
  final String label7d;
  final String? title;
  final Duration initialDuration;

  @override
  State<LeaseDurationPicker> createState() => _LeaseDurationPickerState();
}

class _LeaseDurationPickerState extends State<LeaseDurationPicker> {
  late final TextEditingController _amountController;
  late _DurationPreset _preset;
  _DurationUnit _unit = _DurationUnit.hours;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialDuration;
    if (initial == const Duration(hours: 1)) {
      _preset = _DurationPreset.h1;
      _amountController = TextEditingController(text: '12');
    } else if (initial == const Duration(hours: 24)) {
      _preset = _DurationPreset.h24;
      _amountController = TextEditingController(text: '12');
    } else if (initial == const Duration(days: 7)) {
      _preset = _DurationPreset.d7;
      _amountController = TextEditingController(text: '12');
    } else if (initial.inDays > 0 && initial.inHours == initial.inDays * 24) {
      _preset = _DurationPreset.custom;
      _unit = _DurationUnit.days;
      _amountController = TextEditingController(text: '${initial.inDays}');
    } else if (initial.inHours > 0 &&
        initial.inMinutes == initial.inHours * 60) {
      _preset = _DurationPreset.custom;
      _unit = _DurationUnit.hours;
      _amountController = TextEditingController(text: '${initial.inHours}');
    } else {
      _preset = _DurationPreset.custom;
      _unit = _DurationUnit.minutes;
      final mins = initial.inMinutes > 0 ? initial.inMinutes : 12;
      _amountController = TextEditingController(text: '$mins');
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  int get _maxForUnit => switch (_unit) {
    _DurationUnit.minutes => _maxCustomDays * 24 * 60,
    _DurationUnit.hours => _maxCustomDays * 24,
    _DurationUnit.days => _maxCustomDays,
  };

  Duration? _currentDuration() => switch (_preset) {
    _DurationPreset.h1 => const Duration(hours: 1),
    _DurationPreset.h24 => const Duration(hours: 24),
    _DurationPreset.d7 => const Duration(days: 7),
    _DurationPreset.custom => () {
      final amount = int.tryParse(_amountController.text.trim());
      if (amount == null || amount < 1 || amount > _maxForUnit) return null;
      return switch (_unit) {
        _DurationUnit.minutes => Duration(minutes: amount),
        _DurationUnit.hours => Duration(hours: amount),
        _DurationUnit.days => Duration(days: amount),
      };
    }(),
  };

  void _selectPreset(_DurationPreset preset) {
    setState(() => _preset = preset);
    widget.onChanged(_currentDuration());
  }

  void _selectUnit(_DurationUnit unit) {
    setState(() => _unit = unit);
    widget.onChanged(_currentDuration());
    Form.maybeOf(context)?.validate();
  }

  String? _validateAmount(String? value, AppLocalizations l10n) {
    final amount = int.tryParse((value ?? '').trim());
    if (amount == null || amount < 1 || amount > _maxForUnit) {
      return l10n.validationRange(
        l10n.credentialRenewCustomAmount,
        '1',
        '$_maxForUnit',
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (widget.title case final title?)
          Text(title, style: Theme.of(context).textTheme.labelLarge),
        ChoiceGroup(
          semanticLabel: widget.title ?? l10n.credentialRenewCustom,
          labels: [
            widget.label1h,
            widget.label24h,
            widget.label7d,
            l10n.credentialRenewCustom,
          ],
          selectedIndex: _DurationPreset.values.indexOf(_preset),
          onSelected: (index) => _selectPreset(_DurationPreset.values[index]),
        ),
        if (_preset == _DurationPreset.custom) ...[
          const SizedBox(height: 4),
          TextFormField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.credentialRenewCustomAmount,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => widget.onChanged(_currentDuration()),
            validator: (value) => _validateAmount(value, l10n),
          ),
          ChoiceGroup(
            semanticLabel: l10n.credentialRenewCustomAmount,
            labels: [
              l10n.credentialRenewUnitMinutes,
              l10n.credentialRenewUnitHours,
              l10n.credentialRenewUnitDays,
            ],
            selectedIndex: _DurationUnit.values.indexOf(_unit),
            onSelected: (index) => _selectUnit(_DurationUnit.values[index]),
          ),
        ],
      ],
    );
  }
}
