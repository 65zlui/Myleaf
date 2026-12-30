import 'package:flutter/material.dart';

import 'assistant_controller.dart';
import 'assistant_settings_dialog.dart';

class HoverExplanationCard extends StatelessWidget {
  final AssistantState state;
  final VoidCallback onClose;

  const HoverExplanationCard({
    super.key,
    required this.state,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final explanation = state.explanation;

    return Material(
      elevation: 6,
      color: scheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    state.activePassage ?? '',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: onClose,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.close, size: 16, color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            if (state.isLoading)
              const Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text('Translating…'),
                ],
              )
            else if (explanation != null) ...[
              if (explanation.translation.isNotEmpty) ...[
                Text(
                  'Translation',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  explanation.translation,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
              if (explanation.role.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  'Role in text',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  explanation.role,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ] else if (state.errorMessage != null) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error_outline, size: 16, color: scheme.error),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.errorMessage!,
                      style: TextStyle(fontSize: 12.5, color: scheme.error),
                    ),
                  ),
                ],
              ),
              if (!state.hasApiKey) ...[
                const SizedBox(height: 10),
                FilledButton.tonalIcon(
                  onPressed: () => showAssistantSettingsDialog(context),
                  icon: const Icon(Icons.settings_outlined, size: 16),
                  label: const Text('Configure API Key'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
