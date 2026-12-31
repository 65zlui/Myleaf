import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/app_settings_controller.dart';
import '../settings/system_info_service.dart';
import '../workspace/workspace_controller.dart';
import 'package_cache_service.dart';
import 'package_catalog.dart';

Future<void> showPackageManagerDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) => const PackageManagerDialog(),
  );
}

enum _PackageFilter {
  all('All'),
  inDocument('In Document'),
  cached('Cached');

  final String label;
  const _PackageFilter(this.label);
}

/// Cross-platform LaTeX Package Manager tailored for Tectonic:
/// - Lists packages referenced in the active `.tex` document
/// - Curated catalog of common academic LaTeX packages
/// - Inserts `\usepackage{...}` into the active preamble without duplicates
/// - Pre-warms (downloads & caches) any package into the local Tectonic cache
class PackageManagerDialog extends ConsumerStatefulWidget {
  const PackageManagerDialog({super.key});

  @override
  ConsumerState<PackageManagerDialog> createState() =>
      _PackageManagerDialogState();
}

class _PackageManagerDialogState extends ConsumerState<PackageManagerDialog> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _customPkgController = TextEditingController();
  _PackageFilter _filter = _PackageFilter.all;

  TectonicCacheSnapshot? _cache;
  bool _loadingCache = true;
  final Set<String> _prewarming = {};
  final Set<String> _verifiedCached = {};
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _refreshCache();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _customPkgController.dispose();
    super.dispose();
  }

  Future<void> _refreshCache() async {
    if (mounted) setState(() => _loadingCache = true);
    final snapshot = await PackageCacheService.inspectCache();
    if (!mounted) return;
    setState(() {
      _cache = snapshot;
      _loadingCache = false;
    });
  }

  Future<void> _prewarm(String name) async {
    final clean = name.trim();
    if (clean.isEmpty || _prewarming.contains(clean)) return;
    setState(() {
      _prewarming.add(clean);
      _statusMessage = 'Downloading & caching "$clean" via Tectonic…';
      _statusIsError = false;
    });
    final bundleUrl = ref.read(appSettingsProvider).tectonicBundleUrl;
    final result = await PackageCacheService.prewarmPackage(
      clean,
      bundleUrl: bundleUrl.isEmpty ? null : bundleUrl,
    );
    if (!mounted) return;
    setState(() {
      _prewarming.remove(clean);
      _statusMessage = result.message;
      _statusIsError = !result.success;
      if (result.success) _verifiedCached.add(clean);
    });
    if (result.success) {
      await _refreshCache();
    }
  }

  void _insertPackage(String name) {
    final inserted = ref.read(workspaceProvider.notifier).insertPackage(name);
    setState(() {
      if (inserted) {
        _statusMessage = 'Inserted \\usepackage{$name} into active document.';
        _statusIsError = false;
      } else {
        _statusMessage = 'Package "$name" is already in the preamble.';
        _statusIsError = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = ref.watch(workspaceProvider).activeTab;
    final usedPackages = parseUsedPackages(active.document.sourceText);
    final query = _searchController.text.trim().toLowerCase();

    final cachedSet = {
      ...?_cache?.cachedPackageNames,
      ..._verifiedCached,
    };

    // Merge catalog with any custom packages already used in the active doc.
    final catalogMap = {for (final pkg in kCommonLaTeXPackages) pkg.name: pkg};
    final items = <LaTeXPackageInfo>[
      for (final pkg in kCommonLaTeXPackages) pkg,
      for (final name in usedPackages)
        if (!catalogMap.containsKey(name))
          LaTeXPackageInfo(
            name: name,
            category: 'Document',
            description: 'Referenced in ${active.title}',
          ),
    ];

    final filtered = items.where((pkg) {
      if (_filter == _PackageFilter.inDocument && !usedPackages.contains(pkg.name)) {
        return false;
      }
      if (_filter == _PackageFilter.cached && !cachedSet.contains(pkg.name)) {
        return false;
      }
      if (query.isNotEmpty) {
        return pkg.name.toLowerCase().contains(query) ||
            pkg.category.toLowerCase().contains(query) ||
            pkg.description.toLowerCase().contains(query);
      }
      return true;
    }).toList();

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740, maxHeight: 620),
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  Icon(Icons.extension_outlined, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Package Manager',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(width: 10),
                  if (_cache != null)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        _cache!.supportedOnPlatform
                            ? 'Cache: ${SystemInfoService.formatBytes(_cache!.totalBytes)} · ${_cache!.fileCount} files'
                            : 'Remote managed',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.refresh, size: 18),
                    tooltip: 'Refresh cache status',
                    onPressed: _loadingCache ? null : _refreshCache,
                  ),
                  FilledButton.tonal(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),

            // Search + filter + custom package pre-warm bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search, size: 18),
                            hintText: 'Search packages (e.g. amsmath, tikz, ctex)…',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      for (final f in _PackageFilter.values) ...[
                        ChoiceChip(
                          label: Text(
                            f == _PackageFilter.inDocument
                                ? '${f.label} (${usedPackages.length})'
                                : f.label,
                            style: const TextStyle(fontSize: 12),
                          ),
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _customPkgController,
                          onSubmitted: (v) {
                            if (v.trim().isNotEmpty) _prewarm(v);
                          },
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.add_box_outlined, size: 18),
                            hintText: 'Custom package name (e.g. chemfig, minted)…',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () {
                          final name = _customPkgController.text.trim();
                          if (name.isNotEmpty) _insertPackage(name);
                        },
                        icon: const Icon(Icons.playlist_add, size: 16),
                        label: const Text('Insert'),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.tonalIcon(
                        onPressed: _cache?.supportedOnPlatform == false
                            ? null
                            : () {
                                final name = _customPkgController.text.trim();
                                if (name.isNotEmpty) _prewarm(name);
                              },
                        icon: const Icon(Icons.download_outlined, size: 16),
                        label: const Text('Cache'),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            if (_statusMessage != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: (_statusIsError ? scheme.error : scheme.primary)
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      _statusIsError ? Icons.error_outline : Icons.info_outline,
                      size: 15,
                      color: _statusIsError ? scheme.error : scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: _statusIsError ? scheme.error : scheme.onSurface,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 14),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _statusMessage = null),
                    ),
                  ],
                ),
              ),

            // Package List
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        'No matching packages.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final pkg = filtered[index];
                        final inDoc = usedPackages.contains(pkg.name);
                        final isCached = cachedSet.contains(pkg.name);
                        final isBusy = _prewarming.contains(pkg.name);

                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: scheme.outlineVariant.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          pkg.name,
                                          style: const TextStyle(
                                            fontFamily: 'Menlo',
                                            fontWeight: FontWeight.w600,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          pkg.category,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                        if (inDoc) ...[
                                          const SizedBox(width: 6),
                                          _MiniTag(
                                            label: 'In doc',
                                            color: scheme.primary,
                                          ),
                                        ],
                                        if (isCached) ...[
                                          const SizedBox(width: 6),
                                          const _MiniTag(
                                            label: 'Cached',
                                            color: Colors.green,
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      pkg.description,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: inDoc ? null : () => _insertPackage(pkg.name),
                                child: Text(inDoc ? 'Added' : 'Insert'),
                              ),
                              const SizedBox(width: 4),
                              if (isBusy)
                                const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: Padding(
                                    padding: EdgeInsets.all(4),
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  ),
                                )
                              else
                                OutlinedButton(
                                  onPressed: _cache?.supportedOnPlatform == false
                                      ? null
                                      : () => _prewarm(pkg.name),
                                  child: Text(isCached ? 'Re-cache' : 'Cache'),
                                ),
                            ],
                          ),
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

class _MiniTag extends StatelessWidget {
  final String label;
  final Color color;

  const _MiniTag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
