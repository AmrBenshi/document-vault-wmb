import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../domain/models.dart';
import '../viewmodels/app_view_model.dart';
import '../viewmodels/session_view_model.dart';
import '../viewmodels/vault_view_model.dart';
import '../widgets/page_content.dart';
import '../widgets/account_panel.dart';
import '../widgets/benchmark_panel.dart';
import 'vault_forms.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});
  @override
  Widget build(BuildContext context) => const _Collection(categories: false);
}

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});
  @override
  Widget build(BuildContext context) => const _Collection(categories: true);
}

class _Collection extends StatelessWidget {
  const _Collection({required this.categories});
  final bool categories;
  @override
  Widget build(BuildContext context) {
    final vm = context.watch<VaultViewModel>();

    final entries = vm.visibleDocuments;
    final folders = vm.categories ?? const <Category>[];
    final count = categories ? folders.length : entries.length;
    final counts = categories ? vm.documentsPerCategory : const <String, int>{};
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppTheme.wide),
        child: vm.failed
            ? SingleChildScrollView(
                child: EmptyPanel(
                  icon: Icons.error_outline,
                  heading: 'Could not load your vault',
                  description: 'Check local storage and try again.',
                  action: 'Retry',
                  onPressed: vm.load,
                ),
              )
            : vm.loading
            ? const Center(child: CircularProgressIndicator())
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 24),
                itemCount: count + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _header(context, vm, count);
                  }
                  final doc = categories ? null : entries[index - 1];
                  final folder = categories
                      ? folders[index - 1]
                      : vm.category(doc!.categoryId);
                  return _tile(context, doc, folder, counts[folder?.id] ?? 0);
                },
              ),
      ),
    );
  }

  Widget _header(BuildContext context, VaultViewModel vm, int count) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          categories ? 'Categories' : 'Dashboard',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () {
                if (categories) {
                  editCategory(context);
                } else {
                  openEditor(context);
                }
              },
              icon: const Icon(Icons.add),
              label: Text(categories ? 'New category' : 'New document'),
            ),
            if (!categories)
              OutlinedButton.icon(
                onPressed: () =>
                    context.read<AppViewModel>().selectTab(VaultTab.scan),
                icon: const Icon(Icons.document_scanner_outlined),
                label: const Text('Open scanner'),
              ),
          ],
        ),
        if (!categories) ...[
          const SizedBox(height: 20),
          _DocumentSearchField(query: vm.searchQuery),
          const SizedBox(height: AppTheme.gap),
          _DashboardSummary(statistics: vm.statistics),
        ],
        const SizedBox(height: 20),
        if (count == 0)
          EmptyPanel(
            icon: categories
                ? Icons.folder_open_rounded
                : vm.isSearching
                ? Icons.search_off
                : Icons.library_books_outlined,
            heading: categories
                ? 'No categories yet'
                : vm.isSearching
                ? 'No matching documents'
                : 'Your vault is empty',
            description: categories
                ? 'Create a category to group related documents.'
                : vm.isSearching
                ? 'Try searching for another word or phrase.'
                : 'Create your first document and choose a category.',
          ),
        if (count > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              categories
                  ? 'All categories'
                  : vm.isSearching
                  ? 'Search results ($count)'
                  : 'Recent documents',
              style: theme.textTheme.titleMedium,
            ),
          ),
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    Document? doc,
    Category? folder,
    int number,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tint = folder == null
        ? colors.primary
        : categoryColor(folder.colorHex);
    final name = doc?.title ?? folder!.title;
    final signedIn = context.read<SessionViewModel?>()?.account != null;
    final synced = doc?.isSynced ?? folder?.isSynced ?? false;

    void edit() {
      if (doc == null) {
        editCategory(context, folder);
      } else {
        openEditor(context, doc);
      }
    }

    return Card(
      key: ValueKey(doc?.id ?? folder!.id),
      color: colors.surface,
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: edit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 4, 14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: tint,
                foregroundColor:
                    ThemeData.estimateBrightnessForColor(tint) ==
                        Brightness.dark
                    ? Colors.white
                    : Colors.black,
                child: Icon(
                  categories
                      ? Icons.folder_rounded
                      : Icons.description_outlined,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      categories
                          ? '$number document${number == 1 ? '' : 's'}'
                          : folder?.title ?? 'Category unavailable',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (signedIn)
                      Text(
                        synced ? 'Synced' : 'Pending sync',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: synced
                              ? colors.primary
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    if (doc != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          doc.extractedText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'More actions',
                onSelected: (value) async {
                  if (value == 'edit') {
                    edit();
                    return;
                  }
                  await _remove(context, name, doc, folder);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      'Delete',
                      style: TextStyle(color: colors.error),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _remove(
    BuildContext context,
    String name,
    Document? doc,
    Category? folder,
  ) async {
    final colors = Theme.of(context).colorScheme;
    final vm = context.read<VaultViewModel>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(categories ? 'Delete category?' : 'Delete document?'),
        content: SingleChildScrollView(
          child: Text('Remove “$name” from your vault?'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (doc == null) {
        await vm.deleteCategory(folder!.id);
      } else {
        await vm.deleteDocument(doc.id);
      }
      feedback(
        messenger,
        categories ? 'Category deleted.' : 'Document deleted.',
      );
    } catch (e) {
      feedback(messenger, operationError(e));
    }
  }
}

class _DocumentSearchField extends StatefulWidget {
  const _DocumentSearchField({required this.query});
  final String query;

  @override
  State<_DocumentSearchField> createState() => _DocumentSearchFieldState();
}

class _DocumentSearchFieldState extends State<_DocumentSearchField> {
  late final TextEditingController controller = TextEditingController(
    text: widget.query,
  );

  @override
  void didUpdateWidget(covariant _DocumentSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (controller.text != widget.query) {
      controller.value = TextEditingValue(
        text: widget.query,
        selection: TextSelection.collapsed(offset: widget.query.length),
      );
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const ValueKey('document-search'),
      controller: controller,
      textInputAction: TextInputAction.search,
      onChanged: context.read<VaultViewModel>().setSearchQuery,
      decoration: InputDecoration(
        labelText: 'Search documents',
        hintText: 'Title or extracted text',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: widget.query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  controller.clear();
                  context.read<VaultViewModel>().setSearchQuery('');
                },
              ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        ),
      ),
    );
  }
}

class _DashboardSummary extends StatelessWidget {
  const _DashboardSummary({required this.statistics});
  final DashboardStatistics statistics;

  @override
  Widget build(BuildContext context) {
    final documents = _MetricCard(
      icon: Icons.description_outlined,
      label: 'Total documents',
      value: statistics.documentCount.toString(),
      valueKey: 'total-documents',
    );
    final categories = _MetricCard(
      icon: Icons.folder_copy_outlined,
      label: 'Total categories',
      value: statistics.categoryCount.toString(),
      valueKey: 'total-categories',
    );
    final latency = _MetricCard(
      icon: Icons.speed_outlined,
      label: 'Average AI latency',
      value: statistics.averageInferenceMs == null
          ? '—'
          : '${statistics.averageInferenceMs!.toStringAsFixed(1)} ms',
      valueKey: 'average-latency',
      detail: statistics.scanCount == 0
          ? 'No scans yet'
          : '${statistics.scanCount} scanned document${statistics.scanCount == 1 ? '' : 's'}',
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaled = MediaQuery.textScalerOf(context).scale(14);
        if (constraints.maxWidth >= 560 && scaled <= 18) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: documents),
              const SizedBox(width: 10),
              Expanded(child: categories),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: latency),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (scaled > 20 || constraints.maxWidth < 260) ...[
              documents,
              const SizedBox(height: 10),
              categories,
            ] else
              Row(
                children: [
                  Expanded(child: documents),
                  const SizedBox(width: 10),
                  Expanded(child: categories),
                ],
              ),
            const SizedBox(height: 10),
            latency,
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.valueKey,
    this.detail,
  });
  final IconData icon;
  final String label, value, valueKey;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: colors.primary, size: 20),
            const SizedBox(height: 8),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              key: ValueKey(valueKey),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 4),
              Text(
                detail!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final vm = context.watch<AppViewModel>();
    return PageContent(
      title: 'AI Benchmark & Settings',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AccountPanel(),
          Text('Appearance', style: Theme.of(context).textTheme.titleMedium),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(
              dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
            ),
            title: const Text('Dark mode'),
            subtitle: const Text('Saved on this device'),
            value: dark,
            onChanged: vm.setDarkMode,
          ),
          if (vm.settingsWarning != null)
            Text(
              vm.settingsWarning!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const Divider(height: 32),
          const BenchmarkPanel(),
        ],
      ),
    );
  }
}
