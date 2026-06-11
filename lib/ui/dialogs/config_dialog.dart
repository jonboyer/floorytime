import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/app_config.dart';
import '../../models/enums.dart';

/// Modal settings dialog.  Returns the updated [AppConfig] when the user
/// presses Save, or null when they cancel.
Future<AppConfig?> showConfigDialog(
  BuildContext context,
  AppConfig current,
) {
  return showDialog<AppConfig>(
    context: context,
    builder: (ctx) => _ConfigDialog(current: current),
  );
}

// ─── Dialog widget ────────────────────────────────────────────────────────────

class _ConfigDialog extends StatefulWidget {
  final AppConfig current;
  const _ConfigDialog({required this.current});

  @override
  State<_ConfigDialog> createState() => _ConfigDialogState();
}

class _ConfigDialogState extends State<_ConfigDialog> {
  late AppConfig _cfg;

  // Controllers for numeric fields (pre-populated from current config).
  late final TextEditingController _internalWall;
  late final TextEditingController _externalWall;
  late final TextEditingController _doorWidth;
  late final TextEditingController _windowWidth;
  late final TextEditingController _gridSize;
  late final TextEditingController _snapTol;
  late final TextEditingController _alignTol;
  late final TextEditingController _roomLabel;

  @override
  void initState() {
    super.initState();
    _cfg = widget.current;
    _internalWall = _ctrl(_cfg.internalWallThicknessMm);
    _externalWall = _ctrl(_cfg.externalWallThicknessMm);
    _doorWidth = _ctrl(_cfg.doorWidthMm);
    _windowWidth = _ctrl(_cfg.windowWidthMm);
    _gridSize = _ctrl(_cfg.gridSizeMm);
    _snapTol = _ctrl(_cfg.snapToleranceMm);
    _alignTol = _ctrl(_cfg.alignmentToleranceMm);
    _roomLabel = TextEditingController(text: _cfg.defaultRoomLabel);
  }

  static TextEditingController _ctrl(double v) =>
      TextEditingController(text: v.toStringAsFixed(0));

  @override
  void dispose() {
    for (final c in [
      _internalWall, _externalWall, _doorWidth, _windowWidth,
      _gridSize, _snapTol, _alignTol, _roomLabel,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // Parse the controllers back into an AppConfig.
  AppConfig _buildConfig() => _cfg.copyWith(
        internalWallThicknessMm: _parseDouble(_internalWall, _cfg.internalWallThicknessMm),
        externalWallThicknessMm: _parseDouble(_externalWall, _cfg.externalWallThicknessMm),
        doorWidthMm: _parseDouble(_doorWidth, _cfg.doorWidthMm),
        windowWidthMm: _parseDouble(_windowWidth, _cfg.windowWidthMm),
        gridSizeMm: _parseDouble(_gridSize, _cfg.gridSizeMm),
        snapToleranceMm: _parseDouble(_snapTol, _cfg.snapToleranceMm),
        alignmentToleranceMm: _parseDouble(_alignTol, _cfg.alignmentToleranceMm),
        defaultRoomLabel: _roomLabel.text.trim().isEmpty
            ? _cfg.defaultRoomLabel
            : _roomLabel.text.trim(),
      );

  static double _parseDouble(TextEditingController c, double fallback) =>
      double.tryParse(c.text) ?? fallback;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Settings'),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Section('Walls'),
              _MmRow('Internal wall thickness', _internalWall),
              _MmRow('External wall thickness', _externalWall),
              const SizedBox(height: 16),

              const _Section('Openings'),
              _MmRow('Default door width', _doorWidth),
              _MmRow('Default window width', _windowWidth),
              const SizedBox(height: 16),

              const _Section('Grid & Snap'),
              _MmRow('Grid size', _gridSize),
              _MmRow('Snap tolerance', _snapTol),
              _MmRow('Alignment tolerance', _alignTol),
              const SizedBox(height: 16),

              const _Section('Zones'),
              _DropRow<SoftBoundaryStyle>(
                label: 'Default zone line style',
                value: _cfg.softBoundaryStyle,
                items: const [
                  DropdownMenuItem(value: SoftBoundaryStyle.dashed, child: Text('Dashed')),
                  DropdownMenuItem(value: SoftBoundaryStyle.dotted, child: Text('Dotted')),
                  DropdownMenuItem(value: SoftBoundaryStyle.coloured, child: Text('Solid')),
                  DropdownMenuItem(value: SoftBoundaryStyle.hatched, child: Text('Hatched')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _cfg = _cfg.copyWith(softBoundaryStyle: v));
                },
              ),
              const SizedBox(height: 16),

              const _Section('Appearance'),
              _SwitchRow(
                label: 'Show dimensions',
                value: _cfg.dimensionsVisible,
                onChanged: (v) => setState(() => _cfg = _cfg.copyWith(dimensionsVisible: v)),
              ),
              const SizedBox(height: 8),
              _TextRow('Default room label', _roomLabel),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_buildConfig()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

// ─── Helper sub-widgets ───────────────────────────────────────────────────────

class _Section extends StatelessWidget {
  final String title;
  const _Section(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}

class _MmRow extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  const _MmRow(this.label, this.controller);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
          const SizedBox(width: 12),
          SizedBox(
            width: 90,
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              textAlign: TextAlign.end,
              decoration: const InputDecoration(
                isDense: true,
                suffixText: 'mm',
                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                border: OutlineInputBorder(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TextRow extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  const _TextRow(this.label, this.controller);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
          const SizedBox(width: 12),
          SizedBox(
            width: 120,
            child: TextField(
              controller: controller,
              textAlign: TextAlign.end,
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                border: OutlineInputBorder(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DropRow<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  const _DropRow({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
          const SizedBox(width: 12),
          SizedBox(
            width: 140,
            child: InputDecorator(
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                border: OutlineInputBorder(),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<T>(
                  value: value,
                  isDense: true,
                  isExpanded: true,
                  items: items,
                  onChanged: onChanged,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _SwitchRow({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}
