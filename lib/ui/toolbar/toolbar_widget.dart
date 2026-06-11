import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../canvas/tool_registry.dart';
import '../../state/canvas_state_provider.dart';
import 'tool_button.dart';

class ToolbarWidget extends ConsumerWidget {
  const ToolbarWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentTool = ref.watch(
      canvasStateProvider.select((s) => s.currentTool),
    );
    final notifier = ref.read(canvasStateProvider.notifier);
    final registry = ref.read(toolRegistryProvider);
    final theme = Theme.of(context);

    return Container(
      width: 64,
      color: theme.colorScheme.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          for (final reg in registry.registrations) ...[
            if (reg.showDividerBefore)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                child: Divider(height: 1),
              )
            else if (reg != registry.registrations.first)
              const SizedBox(height: 4),
            ToolButton(
              icon: reg.icon,
              tooltip: reg.tooltip,
              isActive: currentTool == reg.mode,
              onTap: () => notifier.setTool(reg.mode),
            ),
          ],
        ],
      ),
    );
  }
}
