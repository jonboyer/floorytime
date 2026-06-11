import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../commands/update_sun_sim_settings_command.dart';
import '../../models/sun_sim_settings.dart';
import '../../state/floor_plan_provider.dart';
import '../../state/sun_sim_provider.dart';
import '../../utils/solar_calculator.dart';

class SunSimPanel extends ConsumerWidget {
  const SunSimPanel({super.key});

  static const double panelWidth = 216.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sunState = ref.watch(sunSimProvider);
    final settings = ref.watch(floorPlanProvider.select((p) => p.sunSimSettings));
    final theme = Theme.of(context);

    final solar = SolarCalculator.calculate(settings.latitude, sunState.dateTime);
    final timeHour =
        sunState.dateTime.hour + sunState.dateTime.minute / 60.0;

    return Container(
      width: panelWidth,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          left: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PanelHeader(solar: solar),
          const Divider(height: 1, thickness: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 4),
              children: [
                const _SectionLabel('Location'),
                _CityDropdown(settings: settings, ref: ref),
                const SizedBox(height: 8),
                const _SectionLabel('Date'),
                _DateRow(sunState: sunState, ref: ref),
                const SizedBox(height: 4),
                _SeasonalRow(sunState: sunState, ref: ref),
                const SizedBox(height: 8),
                const _SectionLabel('Time  (solar)'),
                _TimeRow(timeHour: timeHour, sunState: sunState, ref: ref),
                const SizedBox(height: 8),
                const _SectionLabel('North angle'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    '${settings.northAngleDeg.round()}°  clockwise from up',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'Drag the compass rose to set direction.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const _SectionLabel('Ceiling height'),
                _CeilingField(settings: settings, ref: ref),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────────────────────

class _PanelHeader extends StatelessWidget {
  const _PanelHeader({required this.solar});

  final SolarPosition solar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sunColor = solar.isAboveHorizon
        ? const Color(0xFFFFB300)
        : theme.colorScheme.onSurfaceVariant;

    final info = solar.isAboveHorizon
        ? 'Alt ${solar.altitudeDeg.round()}°  ·  Az ${solar.azimuthDeg.round()}°'
        : 'Sun below horizon';

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Row(
        children: [
          Icon(Icons.wb_sunny_outlined, size: 15, color: sunColor),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sunlight',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(info,
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: sunColor)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Section label ─────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

// ── City dropdown ─────────────────────────────────────────────────────────────

class _CityDropdown extends StatelessWidget {
  const _CityDropdown({required this.settings, required this.ref});

  final SunSimSettings settings;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final matchedCity = kNzCities
        .where((c) => (c.latitude - settings.latitude).abs() < 0.05)
        .firstOrNull;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: DropdownButtonFormField<String>(
        initialValue: matchedCity?.name,
        isExpanded: true,
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          border: OutlineInputBorder(),
        ),
        hint: const Text('Select city'),
        items: kNzCities
            .map((c) => DropdownMenuItem(value: c.name, child: Text(c.name)))
            .toList(),
        onChanged: (name) {
          if (name == null) return;
          final city = kNzCities.firstWhere((c) => c.name == name);
          final updated = settings.copyWith(latitude: city.latitude);
          ref
              .read(floorPlanProvider.notifier)
              .execute(UpdateSunSimSettingsCommand(updated));
        },
      ),
    );
  }
}

// ── Date row ──────────────────────────────────────────────────────────────────

class _DateRow extends StatelessWidget {
  const _DateRow({required this.sunState, required this.ref});

  final SunSimState sunState;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final dt = sunState.dateTime;
    final label =
        '${dt.day} ${_months[dt.month - 1]} ${dt.year}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: OutlinedButton.icon(
        onPressed: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: dt,
            firstDate: DateTime(dt.year - 5),
            lastDate: DateTime(dt.year + 5),
          );
          if (picked != null) {
            ref.read(sunSimProvider.notifier).setDate(picked);
          }
        },
        icon: const Icon(Icons.calendar_today_outlined, size: 14),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          textStyle: const TextStyle(fontSize: 12),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          minimumSize: const Size(0, 32),
        ),
      ),
    );
  }

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
}

// ── Time row (slider + play button) ──────────────────────────────────────────

class _TimeRow extends StatelessWidget {
  const _TimeRow({
    required this.timeHour,
    required this.sunState,
    required this.ref,
  });

  final double timeHour;
  final SunSimState sunState;
  final WidgetRef ref;

  String _fmt(double h) {
    final hh = h.floor().clamp(0, 23);
    final mm = ((h - h.floor()) * 60).round().clamp(0, 59);
    return '${hh.toString().padLeft(2, '0')}:${mm.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isPlaying = sunState.isPlaying;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          SizedBox(
            width: 38,
            child: Text(
              _fmt(timeHour),
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              textAlign: TextAlign.center,
            ),
          ),
          Expanded(
            child: Slider(
              value: timeHour.clamp(0.0, 23.99),
              min: 0,
              max: 24,
              divisions: 144,
              onChanged: (v) {
                if (isPlaying) ref.read(sunSimProvider.notifier).togglePlay();
                ref.read(sunSimProvider.notifier).setHour(v);
              },
            ),
          ),
          Tooltip(
            message: isPlaying ? 'Pause' : 'Play day (×60 speed)',
            waitDuration: const Duration(milliseconds: 600),
            child: InkWell(
              onTap: () => ref.read(sunSimProvider.notifier).togglePlay(),
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  isPlaying ? Icons.pause : Icons.play_arrow,
                  size: 18,
                  color: isPlaying
                      ? const Color(0xFFFFB300)
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Seasonal shortcuts ────────────────────────────────────────────────────────

class _SeasonalRow extends StatelessWidget {
  const _SeasonalRow({required this.sunState, required this.ref});

  final SunSimState sunState;
  final WidgetRef ref;

  void _setDay(int month, int day) {
    final dt = sunState.dateTime;
    ref.read(sunSimProvider.notifier).setDate(
          DateTime(dt.year, month, day),
        );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          _SeasonChip(label: 'Dec 21', tooltip: 'NZ summer solstice', onTap: () => _setDay(12, 21)),
          _SeasonChip(label: 'Mar 20', tooltip: 'Autumn equinox',     onTap: () => _setDay(3, 20)),
          _SeasonChip(label: 'Jun 21', tooltip: 'NZ winter solstice', onTap: () => _setDay(6, 21)),
          _SeasonChip(label: 'Sep 22', tooltip: 'Spring equinox',     onTap: () => _setDay(9, 22)),
        ],
      ),
    );
  }
}

class _SeasonChip extends StatelessWidget {
  const _SeasonChip({
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  final String label;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 600),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Ceiling height field ──────────────────────────────────────────────────────

class _CeilingField extends StatefulWidget {
  const _CeilingField({required this.settings, required this.ref});

  final SunSimSettings settings;
  final WidgetRef ref;

  @override
  State<_CeilingField> createState() => _CeilingFieldState();
}

class _CeilingFieldState extends State<_CeilingField> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
        text: widget.settings.ceilingHeightMm.round().toString());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_CeilingField old) {
    super.didUpdateWidget(old);
    // Sync external changes (e.g. undo) without clobbering an active edit.
    final newText = widget.settings.ceilingHeightMm.round().toString();
    if (!_ctrl.value.composing.isValid && _ctrl.text != newText) {
      _ctrl.text = newText;
    }
  }

  void _commit() {
    final mm = double.tryParse(_ctrl.text.trim());
    if (mm != null && mm >= 200 && mm <= 6000) {
      widget.ref
          .read(floorPlanProvider.notifier)
          .execute(UpdateSunSimSettingsCommand(
            widget.settings.copyWith(ceilingHeightMm: mm),
          ));
    } else {
      _ctrl.text = widget.settings.ceilingHeightMm.round().toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: SizedBox(
        height: 32,
        child: TextField(
          controller: _ctrl,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textAlign: TextAlign.right,
          style: const TextStyle(fontSize: 12),
          decoration: const InputDecoration(
            isDense: true,
            suffixText: 'mm',
            border: OutlineInputBorder(),
            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          ),
          onSubmitted: (_) => _commit(),
          onEditingComplete: _commit,
          onTapOutside: (_) => _commit(),
        ),
      ),
    );
  }
}
