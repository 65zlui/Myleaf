import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:myleaf_core/myleaf_core.dart';

/// Opens the cross-platform BibTeX import dialog (macOS / Windows / Web / Mobile).
Future<List<BibTeXEntry>?> showBibTeXImportDialog(BuildContext context) {
  return showDialog<List<BibTeXEntry>>(
    context: context,
    builder: (context) => const BibTeXImportDialog(),
  );
}

class BibTeXImportDialog extends StatefulWidget {
  const BibTeXImportDialog({super.key});

  @override
  State<BibTeXImportDialog> createState() => _BibTeXImportDialogState();
}

class _BibTeXImportDialogState extends State<BibTeXImportDialog> {
  List<BibTeXEntry> _entries = const [];
  final Set<String> _selectedIds = {};
  String _fileName = '';
  String _query = '';
  String? _error;

  Future<void> _pickBibFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['bib'],
      );
      if (files.isEmpty) return;

      final file = files.first;
      final bytes = await file.readAsBytes();

      final content = utf8.decode(bytes, allowMalformed: true);
      final parsed = BibTeXParser.parse(content);
      setState(() {
        _entries = parsed;
        _fileName = file.name;
        _selectedIds.clear();
        _error = null;
      });
    } catch (e) {
      setState(() {
        _entries = const [];
        _fileName = '';
        _selectedIds.clear();
        _error = e.toString();
      });
    }
  }

  void _pasteSample() {
    const sample = '''
@inproceedings{vaswani2017attention,
  title = {Attention Is All You Need},
  author = {Vaswani, Ashish and Shazeer, Noam and Parmar, Niki and Uszkoreit, Jakob},
  year = {2017}
}
@article{DBLP:journals/corr/abs-2401.12345,
  title = {Lightweight Local LaTeX Workflows},
  author = {Zhang, Rui},
  year = {2026}
}
''';
    final parsed = BibTeXParser.parse(sample);
    setState(() {
      _entries = parsed;
      _fileName = 'sample.bib';
      _selectedIds.clear();
      _error = null;
    });
  }

  List<BibTeXEntry> get _filtered {
    if (_query.trim().isEmpty) return _entries;
    final q = _query.trim().toLowerCase();
    return _entries.where((e) {
      return e.id.toLowerCase().contains(q) ||
          e.title.toLowerCase().contains(q) ||
          e.author.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final filtered = _filtered;

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 520),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                children: [
                  const Icon(Icons.menu_book_outlined, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Import BibTeX',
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _pickBibFile,
                    icon: const Icon(Icons.folder_open, size: 17),
                    label: Text(_fileName.isEmpty ? 'Choose .bib file…' : _fileName),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _pasteSample,
                    child: const Text('Load Sample'),
                  ),
                  const Spacer(),
                  Text(
                    '${_entries.length} entries',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            if (_entries.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search, size: 18),
                    hintText: 'Search by title, author, or citation key…',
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
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(fontSize: 12, color: scheme.error),
                  ),
                ),
              ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        _entries.isEmpty
                            ? 'Choose a .bib file or load sample entries.'
                            : 'No matching entries.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final entry = filtered[index];
                        final checked = _selectedIds.contains(entry.id);
                        return CheckboxListTile(
                          value: checked,
                          controlAffinity: ListTileControlAffinity.leading,
                          dense: true,
                          title: Text(
                            entry.title.isEmpty ? entry.id : entry.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            entry.displayString,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          secondary: Text(
                            '@${entry.type}',
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                          ),
                          onChanged: (value) {
                            setState(() {
                              if (value == true) {
                                _selectedIds.add(entry.id);
                              } else {
                                _selectedIds.remove(entry.id);
                              }
                            });
                          },
                        );
                      },
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Text(
                    '${_selectedIds.length} selected',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: _selectedIds.isEmpty
                        ? null
                        : () {
                            final selected = _entries
                                .where((e) => _selectedIds.contains(e.id))
                                .toList(growable: false);
                            Navigator.of(context).pop(selected);
                          },
                    icon: const Icon(Icons.add_link, size: 17),
                    label: const Text('Insert \\cite{...}'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
