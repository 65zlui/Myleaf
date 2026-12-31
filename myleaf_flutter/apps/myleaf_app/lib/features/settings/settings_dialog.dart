import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../assistant/assistant_controller.dart';
import '../packages/package_manager_dialog.dart';
import '../workspace/project_history_controller.dart';
import '../workspace/workspace_controller.dart';
import 'app_settings_controller.dart';
import 'performance_panel.dart';
import 'system_info_service.dart';
import 'update_checker_service.dart';

/// 4-tab Settings dialog mirroring native macOS `SettingsView`:
/// General / Tools / Performance / Assistant.
Future<void> showSettingsDialog(
  BuildContext context, {
  int initialTab = 0,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => SettingsDialog(initialTab: initialTab),
  );
}

class SettingsDialog extends ConsumerStatefulWidget {
  final int initialTab;

  const SettingsDialog({
    super.key,
    this.initialTab = 0,
  });

  @override
  ConsumerState<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends ConsumerState<SettingsDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  late final TextEditingController _baseUrlController;
  late final TextEditingController _modelController;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _piPathController;
  late final TextEditingController _bundleUrlController;
  bool _obscureKey = true;

  ToolStatusInfo? _tectonicInfo;
  ToolStatusInfo? _pandocInfo;
  ToolStatusInfo? _piInfo;
  CacheUsageInfo? _cacheInfo;
  bool _loadingTools = true;
  bool _checkingUpdates = false;
  LatestReleaseInfo? _latestRelease;
  String? _updateError;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 3),
    );

    final assistant = ref.read(assistantProvider);
    final appSettings = ref.read(appSettingsProvider);
    _baseUrlController = TextEditingController(text: assistant.baseUrl);
    _modelController = TextEditingController(text: assistant.model);
    _apiKeyController = TextEditingController(text: assistant.apiKey);
    _piPathController = TextEditingController(text: assistant.piPath);
    _bundleUrlController = TextEditingController(text: appSettings.tectonicBundleUrl);

    Future<void>.microtask(_loadInitialData);
  }

  Future<void> _loadInitialData() async {
    await ref.read(appSettingsProvider.notifier).loadIfNeeded();
    await ref.read(assistantProvider.notifier).loadSettingsIfNeeded();
    if (!mounted) return;
    final assistant = ref.read(assistantProvider);
    final appSettings = ref.read(appSettingsProvider);
    if (_bundleUrlController.text != appSettings.tectonicBundleUrl) {
      _bundleUrlController.text = appSettings.tectonicBundleUrl;
    }
    if (_apiKeyController.text != assistant.apiKey) {
      _apiKeyController.text = assistant.apiKey;
    }
    if (_baseUrlController.text != assistant.baseUrl) {
      _baseUrlController.text = assistant.baseUrl;
    }
    if (_modelController.text != assistant.model) {
      _modelController.text = assistant.model;
    }
    if (_piPathController.text != assistant.piPath) {
      _piPathController.text = assistant.piPath;
    }
    await _refreshSystemInfo();
  }

  Future<void> _refreshSystemInfo() async {
    if (mounted) setState(() => _loadingTools = true);
    final piPath = ref.read(assistantProvider).piPath;
    final results = await Future.wait([
      SystemInfoService.detectTectonic(),
      SystemInfoService.detectPandoc(),
      SystemInfoService.detectPiCli(configuredPath: piPath),
      SystemInfoService.inspectCacheUsage(),
    ]);
    if (!mounted) return;
    setState(() {
      _tectonicInfo = results[0] as ToolStatusInfo;
      _pandocInfo = results[1] as ToolStatusInfo;
      _piInfo = results[2] as ToolStatusInfo;
      _cacheInfo = results[3] as CacheUsageInfo;
      _loadingTools = false;
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _baseUrlController.dispose();
    _modelController.dispose();
    _apiKeyController.dispose();
    _piPathController.dispose();
    _bundleUrlController.dispose();
    super.dispose();
  }

  Future<void> _checkForUpdates() async {
    setState(() {
      _checkingUpdates = true;
      _updateError = null;
    });
    try {
      final info = await UpdateCheckerService.fetchLatestRelease();
      if (!mounted) return;
      setState(() {
        _latestRelease = info;
        _checkingUpdates = false;
        if (info == null) {
          _updateError = 'Could not fetch latest release info.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checkingUpdates = false;
        _updateError = 'Update check failed: $e';
      });
    }
  }

  Future<void> _saveAssistantSettings() async {
    await ref.read(assistantProvider.notifier).updateSettings(
          baseUrl: _baseUrlController.text,
          model: _modelController.text,
          apiKey: _apiKeyController.text,
          piPath: _piPathController.text,
        );
    await _refreshSystemInfo();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Assistant settings saved'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740, maxHeight: 620),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  const Icon(Icons.settings_outlined, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Settings',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const Spacer(),
                  FilledButton.tonal(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
            TabBar(
              controller: _tabController,
              tabs: const [
                Tab(icon: Icon(Icons.tune, size: 17), text: 'General'),
                Tab(icon: Icon(Icons.build_outlined, size: 17), text: 'Tools'),
                Tab(icon: Icon(Icons.speed_outlined, size: 17), text: 'Performance'),
                Tab(icon: Icon(Icons.auto_awesome_outlined, size: 17), text: 'Assistant'),
              ],
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildGeneralTab(scheme),
                  _buildToolsTab(scheme),
                  _buildPerformanceTab(scheme),
                  _buildAssistantTab(scheme),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGeneralTab(ColorScheme scheme) {
    final settings = ref.watch(appSettingsProvider);
    final history = ref.watch(projectHistoryProvider);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _SectionHeader(icon: Icons.edit_note, title: 'Editor'),
        _SettingsCard(
          scheme: scheme,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-save'),
                subtitle: Text(
                  'Automatically save changes every ${settings.autoSaveIntervalSeconds} seconds',
                ),
                value: settings.autoSaveEnabled,
                onChanged: (value) {
                  ref.read(appSettingsProvider.notifier).setAutoSaveEnabled(value);
                },
              ),
              Text(
                'Auto-save writes to the document\'s file path. Unsaved new tabs are skipped until saved to a location first.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _SectionHeader(icon: Icons.history, title: 'Recent History'),
        _SettingsCard(
          scheme: scheme,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${history.length} recent file(s) stored'),
                    const SizedBox(height: 2),
                    Text(
                      'Capped at ${ProjectHistoryController.maxItems} most recent .tex and .pdf files.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: history.isEmpty
                    ? null
                    : () => ref.read(projectHistoryProvider.notifier).clear(),
                child: const Text('Clear'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _SectionHeader(icon: Icons.system_update_outlined, title: 'Updates'),
        _SettingsCard(
          scheme: scheme,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _checkingUpdates
                          ? 'Checking GitHub Releases…'
                          : _latestRelease != null
                              ? 'Latest release: ${_latestRelease!.tag}'
                              : _updateError ?? 'Check GitHub for the latest release.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: _updateError != null ? scheme.error : null,
                          ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _checkingUpdates ? null : _checkForUpdates,
                    child: _checkingUpdates
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Check for Updates'),
                  ),
                ],
              ),
              if (_latestRelease != null && _latestRelease!.notes.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  _latestRelease!.notes.trim(),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        _SectionHeader(icon: Icons.inventory_2_outlined, title: 'Installation'),
        _SettingsCard(
          scheme: scheme,
          child: Column(
            children: [
              _InfoRow(label: 'Application', value: 'myleaf (Flutter)'),
              const SizedBox(height: 6),
              _InfoRow(
                label: 'Platform',
                value: SystemInfoService.platformLabel(),
              ),
              const SizedBox(height: 6),
              const _InfoRow(label: 'Release Channel', value: 'github.com/65zlui/Myleaf'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildToolsTab(ColorScheme scheme) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            const _SectionHeader(
              icon: Icons.build_outlined,
              title: 'Managed Tools',
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _loadingTools ? null : _refreshSystemInfo,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (_loadingTools)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          _ToolStatusCard(
            scheme: scheme,
            icon: Icons.description_outlined,
            displayName: 'Tectonic',
            description: 'Modern self-contained LaTeX engine used for fast local builds.',
            info: _tectonicInfo,
          ),
          const SizedBox(height: 10),
          _ToolStatusCard(
            scheme: scheme,
            icon: Icons.swap_horiz,
            displayName: 'Pandoc',
            description: 'Document converter used for exporting .tex to Word (.docx).',
            info: _pandocInfo,
          ),
          const SizedBox(height: 20),
          const _SectionHeader(
            icon: Icons.cloud_sync_outlined,
            title: 'Bundle Source (Tectonic -b)',
          ),
          _SettingsCard(
            scheme: scheme,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _bundleUrlController,
                  decoration: const InputDecoration(
                    labelText: 'Custom bundle URL or local path',
                    hintText: 'Leave empty for official default',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Overrides Tectonic\'s default bundle repository for both compiling and Package Manager pre-warming.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: () async {
                          _bundleUrlController.clear();
                          await ref
                              .read(appSettingsProvider.notifier)
                              .setTectonicBundleUrl('');
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Reset to default Tectonic bundle source'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                        child: const Text('Use Default'),
                      ),
                      FilledButton.tonal(
                        onPressed: () async {
                          await ref
                              .read(appSettingsProvider.notifier)
                              .setTectonicBundleUrl(_bundleUrlController.text);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Bundle source saved'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                        child: const Text('Save Source'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _SectionHeader(icon: Icons.storage_outlined, title: 'Disk Usage'),
          _SettingsCard(
            scheme: scheme,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _InfoRow(
                  label: 'Tectonic package cache',
                  value: SystemInfoService.formatBytes(
                    _cacheInfo?.tectonicCacheBytes ?? 0,
                  ),
                ),
                const SizedBox(height: 6),
                _InfoRow(
                  label: 'Incremental build cache',
                  value: SystemInfoService.formatBytes(
                    _cacheInfo?.buildCacheBytes ?? 0,
                  ),
                ),
                const Divider(height: 18),
                _InfoRow(
                  label: 'Total cache',
                  value: SystemInfoService.formatBytes(
                    _cacheInfo?.totalCacheBytes ?? 0,
                  ),
                  bold: true,
                ),
                const SizedBox(height: 8),
                Text(
                  'Tools directory: ${_cacheInfo?.toolsDirectoryLabel ?? '-'}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final freed = await SystemInfoService.clearBuildCache();
                          await _refreshSystemInfo();
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Cleared build cache (${SystemInfoService.formatBytes(freed)} freed)',
                              ),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                        icon: const Icon(Icons.cleaning_services_outlined, size: 15),
                        label: const Text('Clear Build Cache'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => showPackageManagerDialog(context),
                        icon: const Icon(Icons.extension_outlined, size: 16),
                        label: const Text('Open Package Manager'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPerformanceTab(ColorScheme scheme) {
    return PerformancePanel(
      buildCacheBytes: _cacheInfo?.buildCacheBytes ?? 0,
      onRefreshCache: _refreshSystemInfo,
    );
  }

  Widget _buildAssistantTab(ColorScheme scheme) {
    final assistant = ref.watch(assistantProvider);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const _SectionHeader(
          icon: Icons.translate,
          title: 'PDF Hover Explanation',
        ),
        _SettingsCard(
          scheme: scheme,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Enable translation and explanation'),
                subtitle: const Text(
                  'Shows the Inspect / Translate action when selecting text in PDF preview or standalone reader mode.',
                ),
                value: assistant.hoverEnabled,
                onChanged: (value) {
                  ref.read(assistantProvider.notifier).setHoverEnabled(value);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const _SectionHeader(icon: Icons.key_outlined, title: 'DeepSeek API'),
        _SettingsCard(
          scheme: scheme,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _apiKeyController,
                obscureText: _obscureKey,
                decoration: InputDecoration(
                  labelText: 'API Key',
                  hintText: 'sk-...',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureKey ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      size: 18,
                    ),
                    onPressed: () => setState(() => _obscureKey = !_obscureKey),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _baseUrlController,
                decoration: const InputDecoration(
                  labelText: 'Base URL',
                  hintText: 'https://api.deepseek.com/v1',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _modelController,
                decoration: const InputDecoration(
                  labelText: 'Model',
                  hintText: 'deepseek-chat',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Stored securely on this device (Keychain / Credential Manager / Keystore).',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const _SectionHeader(
          icon: Icons.terminal_outlined,
          title: 'Literature Assistant (pi CLI)',
        ),
        _SettingsCard(
          scheme: scheme,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _piPathController,
                decoration: const InputDecoration(
                  labelText: 'pi executable path',
                  hintText: 'Auto-detect when empty',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _piInfo?.installed == true
                    ? 'Detected: ${_piInfo!.path}'
                    : 'pi CLI not detected on PATH',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: _piInfo?.installed == true
                          ? Colors.green
                          : scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _saveAssistantSettings,
            icon: const Icon(Icons.save_outlined, size: 16),
            label: const Text('Save Assistant Settings'),
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;

  const _SectionHeader({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 6),
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final ColorScheme scheme;
  final Widget child;

  const _SettingsCard({required this.scheme, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: child,
    );
  }
}

class _ToolStatusCard extends StatelessWidget {
  final ColorScheme scheme;
  final IconData icon;
  final String displayName;
  final String description;
  final ToolStatusInfo? info;

  const _ToolStatusCard({
    required this.scheme,
    required this.icon,
    required this.displayName,
    required this.description,
    required this.info,
  });

  @override
  Widget build(BuildContext context) {
    final installed = info?.installed == true;
    return _SettingsCard(
      scheme: scheme,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 24,
            color: installed ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      displayName,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    if (info?.version != null) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          info!.version!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                if (installed && info?.path != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    info!.sizeBytes != null
                        ? '${SystemInfoService.formatBytes(info!.sizeBytes!)} · ${info!.path}'
                        : info!.path!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Chip(
            visualDensity: VisualDensity.compact,
            avatar: Icon(
              installed ? Icons.check_circle : Icons.cancel_outlined,
              size: 16,
              color: installed ? Colors.green : Colors.orange,
            ),
            label: Text(
              installed ? 'Installed' : 'Not found',
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _InfoRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
          fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
        );
    return Row(
      children: [
        Text(label, style: style),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: style?.copyWith(
              color: bold ? null : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
