import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:myleaf_core/myleaf_core.dart';

/// Loads and decrypts all 19 built-in templates from `assets/templates.mlpack`
/// using `myleaf_core`'s pure-Dart AES-256-GCM `TemplatePackCrypto`.
final templatesProvider = FutureProvider<List<Template>>((ref) async {
  final byteData = await rootBundle.load('assets/${TemplatePackCrypto.fileName}');
  final bytes = byteData.buffer.asUint8List(
    byteData.offsetInBytes,
    byteData.lengthInBytes,
  );
  return TemplatePackCrypto.decodeTemplates(bytes);
});

Future<Template?> showTemplatePickerDialog(BuildContext context) {
  return showDialog<Template>(
    context: context,
    builder: (context) => const TemplatePickerDialog(),
  );
}

class TemplatePickerDialog extends ConsumerStatefulWidget {
  const TemplatePickerDialog({super.key});

  @override
  ConsumerState<TemplatePickerDialog> createState() => _TemplatePickerDialogState();
}

class _TemplatePickerDialogState extends ConsumerState<TemplatePickerDialog> {
  TemplateCategory _category = TemplateCategory.conference;
  String _query = '';

  IconData _iconFor(TemplateCategory category) {
    switch (category) {
      case TemplateCategory.conference:
        return Icons.groups_outlined;
      case TemplateCategory.journal:
        return Icons.menu_book_outlined;
      case TemplateCategory.thesis:
        return Icons.school_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncTemplates = ref.watch(templatesProvider);
    final scheme = Theme.of(context).colorScheme;

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 520),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                children: [
                  const Icon(Icons.dashboard_outlined, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Choose a Template',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: asyncTemplates.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Failed to load templates: $err'),
                  ),
                ),
                data: (all) {
                  final filtered = all.where((t) {
                    if (t.category != _category) return false;
                    if (_query.trim().isEmpty) return true;
                    final q = _query.trim().toLowerCase();
                    return t.name.toLowerCase().contains(q) ||
                        t.subtitle.toLowerCase().contains(q);
                  }).toList();

                  return Row(
                    children: [
                      SizedBox(
                        width: 170,
                        child: ListView(
                          padding: const EdgeInsets.all(8),
                          children: TemplateCategory.values.map((cat) {
                            final selected = cat == _category;
                            final count = all.where((t) => t.category == cat).length;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: ListTile(
                                dense: true,
                                selected: selected,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                selectedTileColor: scheme.primaryContainer,
                                leading: Icon(_iconFor(cat), size: 18),
                                title: Text(cat.displayName),
                                trailing: Text(
                                  '$count',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                                onTap: () => setState(() => _category = cat),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: TextField(
                                onChanged: (v) => setState(() => _query = v),
                                decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.search, size: 18),
                                  hintText: 'Search templates…',
                                  isDense: true,
                                  filled: true,
                                  fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: filtered.isEmpty
                                  ? const Center(child: Text('No matching templates'))
                                  : GridView.builder(
                                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                                      gridDelegate:
                                          const SliverGridDelegateWithMaxCrossAxisExtent(
                                        maxCrossAxisExtent: 220,
                                        mainAxisExtent: 120,
                                        mainAxisSpacing: 10,
                                        crossAxisSpacing: 10,
                                      ),
                                      itemCount: filtered.length,
                                      itemBuilder: (context, index) {
                                        final template = filtered[index];
                                        return _TemplateCard(
                                          template: template,
                                          onTap: () => Navigator.of(context).pop(template),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  final Template template;
  final VoidCallback onTap;

  const _TemplateCard({
    required this.template,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.article_outlined, color: scheme.primary, size: 22),
              const Spacer(),
              Text(
                template.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                template.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
