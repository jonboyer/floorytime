import 'package:flutter/material.dart';

class ToolButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isActive;
  final VoidCallback onTap;

  /// Override the icon/label colour (e.g. to dim an inactive save button).
  final Color? iconColor;

  const ToolButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isActive = false,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = isActive
        ? theme.colorScheme.primaryContainer
        : Colors.transparent;
    final defaultFg = isActive
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onSurfaceVariant;
    final fg = iconColor ?? defaultFg;
    final labelColor = isActive
        ? theme.colorScheme.onPrimaryContainer
        : (iconColor ?? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7));

    // Extract just the first word of the tooltip as the label (e.g. "Select",
    // "Draw Room" → "Room", "Place Door" → "Door").
    final labelText = _shortLabel(tooltip);

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 56,
          height: 52,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Main icon + label centred in the button cell.
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: fg, size: 20),
                  const SizedBox(height: 2),
                  Text(
                    labelText,
                    style: TextStyle(
                      fontSize: 9,
                      color: labelColor,
                      fontWeight:
                          isActive ? FontWeight.w600 : FontWeight.normal,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
              // Shortcut badge at bottom-right
              if (_shortcutKey(tooltip) != null)
                Positioned(
                  right: 3,
                  bottom: 3,
                  child: Text(
                    _shortcutKey(tooltip)!,
                    style: TextStyle(
                      fontSize: 8,
                      color: (iconColor ?? defaultFg).withValues(alpha: 0.55),
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static String? _shortcutKey(String tooltip) {
    final match = RegExp(r'\(([A-Z])\)').firstMatch(tooltip);
    return match?.group(1);
  }

  /// Returns a short display label from the tooltip string.
  /// "Select  (S)" → "Select"
  /// "Draw Room  (R)" → "Room"
  /// "Place Door  (D)" → "Door"
  /// "Place Window  (W)" → "Window"
  /// "Zone  (B)  — ..." → "Zone"
  static String _shortLabel(String tooltip) {
    final base = tooltip.split(RegExp(r'\s{2}|\s—')).first.trim();
    if (base.startsWith('Draw ')) return base.substring(5);
    if (base.startsWith('Place ')) return base.substring(6);
    if (base.startsWith('Soft ')) return 'Zone';
    return base;
  }
}
