import 'package:flutter/material.dart';
import '../services/translation_service.dart';
import '../theme/colors.dart';

/// Quick dialog to add a single preset duration using Hours + Minutes (or total minutes).
Future<int?> showAddPresetDialog(BuildContext context) {
  return showDialog<int>(
    context: context,
    builder: (ctx) => const _AddPresetDialog(),
  );
}

class _AddPresetDialog extends StatefulWidget {
  const _AddPresetDialog();

  @override
  State<_AddPresetDialog> createState() => _AddPresetDialogState();
}

class _AddPresetDialogState extends State<_AddPresetDialog> {
  final TextEditingController _hoursCtrl = TextEditingController();
  final TextEditingController _minutesCtrl = TextEditingController();
  String? _errorKey;

  @override
  void dispose() {
    _hoursCtrl.dispose();
    _minutesCtrl.dispose();
    super.dispose();
  }

  int? _computeTotalMinutes() {
    final hText = _hoursCtrl.text.trim();
    final mText = _minutesCtrl.text.trim();
    if (hText.isEmpty && mText.isEmpty) return null;

    final h = hText.isEmpty ? 0 : int.tryParse(hText);
    final m = mText.isEmpty ? 0 : int.tryParse(mText);
    if (h == null || m == null || h < 0 || m < 0) return -1;
    return h * 60 + m;
  }

  String _formatPreview(int minutes, TranslationService t) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    final hUnit = t.translate('home.hours');
    final mUnit = t.translate('home.minutes');
    if (h > 0 && m > 0) return '$h$hUnit $m$mUnit';
    if (h > 0) return '$h$hUnit';
    return '$m $mUnit';
  }

  void _onAdd() {
    final total = _computeTotalMinutes();
    if (total == null) {
      setState(() => _errorKey = 'editPresets.fillAll');
      return;
    }
    if (total < 1 || total > 100800) {
      setState(() => _errorKey = 'editPresets.invalidRange');
      return;
    }
    Navigator.of(context).pop(total);
  }

  @override
  Widget build(BuildContext context) {
    final t = TranslationService.of(context);
    final theme = Theme.of(context);
    final total = _computeTotalMinutes();

    return AlertDialog(
      title: Text(t.translate('editPresets.addPreset')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _hoursCtrl,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  onChanged: (_) => setState(() => _errorKey = null),
                  decoration: InputDecoration(
                    labelText: t.translate('home.hoursLabel'),
                    hintText: '0',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Text(':', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
              ),
              Expanded(
                child: TextField(
                  controller: _minutesCtrl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  onChanged: (_) => setState(() => _errorKey = null),
                  onSubmitted: (_) => _onAdd(),
                  decoration: InputDecoration(
                    labelText: t.translate('home.minutesLabel'),
                    hintText: '25',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          if (total != null && total >= 1 && total <= 100800) ...[
            const SizedBox(height: 12),
            Text(
              '${_formatPreview(total, t)} ($total ${t.translate('settings.min')})',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (_errorKey != null) ...[
            const SizedBox(height: 10),
            Text(
              t.translate(_errorKey!),
              style: TextStyle(
                color: theme.colorScheme.error,
                fontSize: 13,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.translate('common.cancel')),
        ),
        ElevatedButton(
          onPressed: _onAdd,
          child: Text(t.translate('common.save')),
        ),
      ],
    );
  }
}

class EditFixedPresetsDialog extends StatefulWidget {
  final List<int> currentOptions;

  const EditFixedPresetsDialog({super.key, required this.currentOptions});

  @override
  State<EditFixedPresetsDialog> createState() => _EditFixedPresetsDialogState();
}

class _EditFixedPresetsDialogState extends State<EditFixedPresetsDialog> {
  late List<TextEditingController> _controllers;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final initial = widget.currentOptions.isNotEmpty
        ? widget.currentOptions
        : [60, 90, 120, 180];
    _controllers = initial
        .map((v) => TextEditingController(text: v.toString()))
        .toList();
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  String _formatReadable(int minutes, TranslationService t) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    final hUnit = t.translate('home.hours');
    final mUnit = t.translate('home.minutes');
    if (h > 0 && m > 0) return '$h$hUnit $m$mUnit';
    if (h > 0) return '$h$hUnit';
    return '$m $mUnit';
  }

  void _addRow() {
    final existing = _controllers
        .map((c) => int.tryParse(c.text.trim()))
        .whereType<int>()
        .toSet();
    const candidates = [45, 25, 15, 30, 50, 75, 150, 240];
    final nextVal = candidates.firstWhere(
      (v) => !existing.contains(v),
      orElse: () => 45,
    );
    setState(() {
      _errorMessage = null;
      _controllers.add(TextEditingController(text: '$nextVal'));
    });
  }

  void _removeRow(int index) {
    if (_controllers.length <= 1) return;
    late final TextEditingController removed;
    setState(() {
      _errorMessage = null;
      removed = _controllers.removeAt(index);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      removed.dispose();
    });
  }

  void _resetDefaults() {
    final oldControllers = List<TextEditingController>.from(_controllers);
    setState(() {
      _errorMessage = null;
      _controllers = [60, 90, 120, 180]
          .map((v) => TextEditingController(text: v.toString()))
          .toList();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in oldControllers) {
        c.dispose();
      }
    });
  }

  void _onSave() {
    final newValues = <int>[];
    for (final c in _controllers) {
      final text = c.text.trim();
      if (text.isEmpty) {
        setState(() {
          _errorMessage = 'editPresets.fillAll';
        });
        return;
      }
      final parsed = int.tryParse(text);
      if (parsed == null || parsed < 1 || parsed > 100800) {
        setState(() {
          _errorMessage = 'editPresets.invalidRange';
        });
        return;
      }
      if (!newValues.contains(parsed)) {
        newValues.add(parsed);
      }
    }

    Navigator.of(context).pop(newValues);
  }

  @override
  Widget build(BuildContext context) {
    final t = TranslationService.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AlertDialog(
      title: Text(t.translate('editPresets.title')),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(t.translate('editPresets.desc')),
              const SizedBox(height: 16),
              for (int i = 0; i < _controllers.length; i++) ...[
                Row(
                  key: ValueKey(_controllers[i]),
                  children: [
                    SizedBox(
                      width: 28,
                      child: Text(
                        '${i + 1}.',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _controllers[i],
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() => _errorMessage = null),
                        decoration: InputDecoration(
                          hintText: t.translate('editPresets.enterMinutes'),
                          suffixText: (() {
                            final v = int.tryParse(_controllers[i].text.trim());
                            if (v != null && v >= 1 && v <= 100800) {
                              return _formatReadable(v, t);
                            }
                            return null;
                          })(),
                          suffixStyle: TextStyle(
                            color: isDark
                                ? AppColors.primaryDark
                                : AppColors.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: _controllers.length > 1
                            ? theme.colorScheme.error
                            : theme.disabledColor,
                      ),
                      onPressed: _controllers.length > 1
                          ? () => _removeRow(i)
                          : null,
                      tooltip: t.translate('common.delete'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _addRow,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(t.translate('editPresets.addPreset')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _resetDefaults,
                  child: Text(
                    t.translate('editPresets.resetDefaults'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  t.translate(_errorMessage!),
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.translate('common.cancel')),
        ),
        ElevatedButton(
          onPressed: _onSave,
          child: Text(t.translate('common.save')),
        ),
      ],
    );
  }
}
