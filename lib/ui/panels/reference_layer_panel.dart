import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/reference_layer.dart';
import '../../state/reference_layer_provider.dart';
import '../../storage/reference_image_loader.dart';

/// Properties panel content shown when a reference layer is loaded and
/// nothing else is selected.
class ReferenceLayerPanel extends ConsumerWidget {
  const ReferenceLayerPanel({super.key, required this.layer});

  final ReferenceLayer layer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final refState = ref.watch(referenceLayerProvider);
    final notifier = ref.read(referenceLayerProvider.notifier);
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Lock toggle ─────────────────────────────────────────────────
          _LockToggle(locked: layer.locked, onToggle: notifier.toggleLock),
          const SizedBox(height: 12),

          // ── Image info ──────────────────────────────────────────────────
          _InfoRow(
            label: 'Size',
            value: '${layer.image.width}×${layer.image.height} px',
          ),
          _InfoRow(
            label: 'Rendered',
            value:
                '${(layer.widthMm / 1000).toStringAsFixed(2)} × ${(layer.heightMm / 1000).toStringAsFixed(2)} m',
          ),
          const SizedBox(height: 16),

          // ── Opacity ─────────────────────────────────────────────────────
          Text('Opacity', style: labelStyle),
          Row(
            children: [
              Expanded(
                child: ExcludeFocus(
                  child: Slider(
                    value: layer.opacity,
                    min: 0.1,
                    max: 1.0,
                    divisions: 18,
                    onChanged: notifier.updateOpacity,
                  ),
                ),
              ),
              SizedBox(
                width: 36,
                child: Text(
                  '${(layer.opacity * 100).round()}%',
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // ── Scale ───────────────────────────────────────────────────────
          Text('Drawing scale', style: labelStyle),
          const SizedBox(height: 6),
          _ScalePresets(layer: layer),
          const SizedBox(height: 16),

          // ── Calibration ─────────────────────────────────────────────────
          Text('Calibration', style: labelStyle),
          const SizedBox(height: 6),
          if (!refState.isCalibrating) ...[
            OutlinedButton.icon(
              icon: const Icon(Icons.straighten, size: 14),
              label: const Text('Calibrate from two points'),
              style: OutlinedButton.styleFrom(
                textStyle: const TextStyle(fontSize: 12),
              ),
              onPressed: notifier.startCalibration,
            ),
            const SizedBox(height: 4),
            Text(
              'Click two known points on the canvas, then enter the distance.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.my_location,
                        size: 14,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          refState.calibPoint1 == null
                              ? 'Click the first reference point on the canvas'
                              : 'Click the second reference point on the canvas',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: notifier.cancelCalibration,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 20),

          // ── Replace / Remove ─────────────────────────────────────────────
          OutlinedButton.icon(
            icon: const Icon(Icons.swap_horiz, size: 14),
            label: const Text('Replace image…'),
            style: OutlinedButton.styleFrom(textStyle: const TextStyle(fontSize: 12)),
            onPressed: () async {
              final image = await ReferenceImageLoader.pickAndLoad();
              if (image == null) return;
              notifier.setLayer(
                ReferenceLayer(
                  image: image,
                  opacity: layer.opacity,
                  scaleMmPerPx: layer.scaleMmPerPx,
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            icon: Icon(Icons.delete_outline, size: 14, color: theme.colorScheme.error),
            label: Text(
              'Remove reference',
              style: TextStyle(color: theme.colorScheme.error, fontSize: 12),
            ),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: theme.colorScheme.error.withValues(alpha: 0.5)),
            ),
            onPressed: notifier.removeLayer,
          ),
        ],
      ),
    );
  }
}

// ─── Scale preset widget ──────────────────────────────────────────────────────

class _ScalePresets extends ConsumerStatefulWidget {
  const _ScalePresets({required this.layer});
  final ReferenceLayer layer;

  @override
  ConsumerState<_ScalePresets> createState() => _ScalePresetsState();
}

class _ScalePresetsState extends ConsumerState<_ScalePresets> {
  // Drawing scale multiplier (1:N → N mm per mm in drawing).
  int _drawingScale = 100;
  // Scan resolution in DPI.
  double _dpi = 150.0;

  static const _scaleOptions = [20, 25, 50, 75, 100, 150, 200, 250, 500, 1000];

  @override
  void initState() {
    super.initState();
    // Back-compute initial drawingScale/DPI from the stored scaleMmPerPx.
    // We fix DPI at 150 and derive the nearest matching scale.
    final approxScale = (widget.layer.scaleMmPerPx * _dpi / 25.4).round();
    _drawingScale = _scaleOptions
        .reduce((a, b) => (a - approxScale).abs() < (b - approxScale).abs() ? a : b);
  }

  void _apply() {
    final scaleMmPerPx = _drawingScale * 25.4 / _dpi;
    ref.read(referenceLayerProvider.notifier).updateScale(scaleMmPerPx);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Text('1 :', style: TextStyle(fontSize: 13)),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButton<int>(
                value: _drawingScale,
                isDense: true,
                isExpanded: true,
                items: _scaleOptions
                    .map((s) => DropdownMenuItem(value: s, child: Text('$s')))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _drawingScale = v);
                  _apply();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                'Scan DPI: ${_dpi.round()}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
        ExcludeFocus(
          child: Slider(
            value: _dpi,
            min: 72,
            max: 600,
            divisions: 24,
            label: '${_dpi.round()} DPI',
            onChanged: (v) {
              setState(() => _dpi = v);
              _apply();
            },
          ),
        ),
        Text(
          '${(widget.layer.scaleMmPerPx).toStringAsFixed(2)} mm/px  ·  '
          '${(widget.layer.widthMm / 1000).toStringAsFixed(1)} × ${(widget.layer.heightMm / 1000).toStringAsFixed(1)} m',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }
}

// ─── Lock toggle ──────────────────────────────────────────────────────────────

class _LockToggle extends StatelessWidget {
  const _LockToggle({required this.locked, required this.onToggle});

  final bool locked;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = locked
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    final bg = locked
        ? theme.colorScheme.primaryContainer.withValues(alpha: 0.5)
        : Colors.transparent;

    return Tooltip(
      message: locked
          ? 'Position locked — click to unlock'
          : 'Click to lock position',
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(6),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: locked
                  ? theme.colorScheme.primary.withValues(alpha: 0.4)
                  : theme.colorScheme.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                locked ? Icons.lock_outline : Icons.lock_open_outlined,
                size: 14,
                color: color,
              ),
              const SizedBox(width: 7),
              Text(
                locked ? 'Position locked' : 'Position unlocked',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Helper ───────────────────────────────────────────────────────────────────

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(value, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
