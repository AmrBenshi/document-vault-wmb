import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../data/scan_service.dart';
import '../../domain/models.dart';
import '../viewmodels/vault_view_model.dart';
import '../widgets/page_content.dart';

Color categoryColor(String hex) =>
    Color(int.parse('ff${hex.substring(1)}', radix: 16));
void feedback(ScaffoldMessengerState messenger, String text) {
  if (messenger.mounted) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
      );
  }
}

String operationError(Object e) =>
    e is StateError ? e.message : 'Could not save changes. Please try again.';

Future<String?> editCategory(BuildContext context, [Category? item]) =>
    showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CategoryDialog(item: item),
    );

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({this.item});
  final Category? item;
  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.item?.title);
  late String selected = widget.item?.colorHex ?? '#2458CA';
  static const colors = {
    '#2458CA': 'Blue',
    '#047857': 'Green',
    '#7738BC': 'Purple',
    '#B64514': 'Orange',
    '#B52351': 'Rose',
    '#16677D': 'Teal',
  };
  bool saving = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final id = await context.read<VaultViewModel>().saveCategory(
        widget.item,
        name.text,
        selected,
      );
      if (!mounted) return;
      feedback(
        ScaffoldMessenger.of(context),
        widget.item == null ? 'Category created.' : 'Category updated.',
      );
      Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = operationError(e);
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      scrollable: true,
      title: Text(widget.item == null ? 'New category' : 'Edit category'),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: name,
              enabled: !saving,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              decoration: const InputDecoration(
                labelText: 'Category name',
                border: OutlineInputBorder(),
                errorMaxLines: 2,
              ),
              validator: (value) => context.read<VaultViewModel>().validateName(
                value,
                widget.item,
              ),
            ),
            const SizedBox(height: 18),
            const Text('Color'),
            const SizedBox(height: 6),
            Wrap(
              children: [
                for (final entry in colors.entries)
                  Semantics(
                    selected: selected == entry.key,
                    child: IconButton(
                      tooltip: entry.value,
                      onPressed: saving
                          ? null
                          : () => setState(() => selected = entry.key),
                      icon: CircleAvatar(
                        radius: 16,
                        backgroundColor: categoryColor(entry.key),
                        child: selected == entry.key
                            ? const Icon(
                                Icons.check,
                                color: Colors.white,
                                size: 20,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(saving ? 'Saving…' : 'Save'),
        ),
      ],
    ),
  );
}

void openEditor(BuildContext context, [Document? document]) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => DocumentEditorScreen(document: document),
    ),
  );
}

class DocumentEditorScreen extends StatefulWidget {
  const DocumentEditorScreen({
    super.key,
    this.document,
    this.scan,
    this.suggestedId,
  });
  final ScanResult? scan;
  final String? suggestedId;
  final Document? document;
  @override
  State<DocumentEditorScreen> createState() => _DocumentEditorScreenState();
}

class _DocumentEditorScreenState extends State<DocumentEditorScreen> {
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(
    text: widget.document?.title ?? widget.scan?.text.split('\n').first,
  );
  late final body = TextEditingController(
    text: widget.document?.extractedText ?? widget.scan?.text,
  );
  late String? selected = widget.document?.categoryId ?? widget.suggestedId;
  bool saving = false;
  String? error;
  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    final model = context.read<VaultViewModel>();
    final categoryId = selected;
    if (model.loading ||
        model.failed ||
        categoryId == null ||
        model.category(categoryId) == null) {
      setState(() => error = 'Choose an existing category.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await model.saveDocument(
        widget.document,
        title.text,
        body.text,
        categoryId,
        scan: widget.scan,
      );
      if (!mounted) return;
      feedback(
        ScaffoldMessenger.of(context),
        widget.document == null ? 'Document created.' : 'Document updated.',
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = operationError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<VaultViewModel>();
    final folders = vm.categories ?? const <Category>[];
    final scan = widget.scan;
    final path = scan?.path ?? widget.document?.imageLocalPath ?? '';
    final id = selected;
    final current = id == null ? null : vm.category(id);
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: PageContent(
            title: 'Document Editor',
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (path.isNotEmpty) ...[
                    _OriginalImage(path: path),
                    const SizedBox(height: AppTheme.gap),
                  ],
                  if (widget.document != null) ...[
                    _SavedDocumentSummary(document: widget.document!),
                    const SizedBox(height: AppTheme.gap),
                  ],
                  if (scan != null) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Processing time · ${scan.total} ms',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text('OCR: ${scan.ocrMs} ms'),
                            Text(
                              'Language: ${scan.language == 'und' ? 'Unknown' : scan.language} ${scan.confidence == null ? '' : '(${(scan.confidence! * 100).toStringAsFixed(1)}%)'} · ${scan.languageMs} ms',
                            ),
                            Text('Classification: ${scan.topicMs} ms'),
                            Text(
                              'Suggested category: ${scan.topic ?? 'No confident match'}',
                            ),
                            if (scan.topic != null &&
                                widget.suggestedId == null &&
                                !folders.any(
                                  (c) =>
                                      c.title.toLowerCase() ==
                                      scan.topic!.toLowerCase(),
                                ))
                              TextButton(
                                onPressed: saving
                                    ? null
                                    : () async {
                                        final model = context
                                            .read<VaultViewModel>();
                                        try {
                                          final created = await model
                                              .saveCategory(
                                                null,
                                                scan.topic!,
                                                '#2458CA',
                                              );
                                          if (mounted) {
                                            setState(() => selected = created);
                                          }
                                        } catch (e) {
                                          if (mounted) {
                                            setState(
                                              () => error = operationError(e),
                                            );
                                          }
                                        }
                                      },
                                child: Text('Create ${scan.topic}'),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: title,
                    enabled: !saving,
                    decoration: const InputDecoration(
                      labelText: 'Title',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        value!.trim().isEmpty ? 'Enter a title.' : null,
                  ),
                  const SizedBox(height: 16),
                  if (vm.failed)
                    TextButton(
                      onPressed: vm.load,
                      child: const Text('Reload categories'),
                    )
                  else if (vm.loading)
                    const LinearProgressIndicator()
                  else if (folders.isEmpty)
                    const Text('Create a category to save this document.')
                  else
                    DropdownButtonFormField<String>(
                      key: ValueKey(current?.id),
                      initialValue: current?.id,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final folder in folders)
                          DropdownMenuItem(
                            value: folder.id,
                            child: Text(
                              folder.title,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: saving
                          ? null
                          : (value) => setState(() => selected = value),
                      validator: (value) =>
                          value == null ? 'Choose a category.' : null,
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: saving || vm.failed || vm.loading
                          ? null
                          : () async {
                              final created = await editCategory(context);
                              if (mounted && created != null) {
                                setState(() => selected = created);
                              }
                            },
                      icon: const Icon(Icons.create_new_folder_outlined),
                      label: const Text('New category'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: body,
                    enabled: !saving,
                    minLines: 5,
                    maxLines: 12,
                    keyboardType: TextInputType.multiline,
                    decoration: InputDecoration(
                      labelText: 'Document text',
                      helperText: scan != null
                          ? 'Review and correct the extracted text before saving.'
                          : null,
                      helperMaxLines: 2,
                      alignLabelWithHint: true,
                      border: const OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        value!.trim().isEmpty ? 'Enter document text.' : null,
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed:
                        saving || vm.failed || vm.loading || folders.isEmpty
                        ? null
                        : save,
                    icon: const Icon(Icons.check),
                    label: Text(saving ? 'Saving…' : 'Save document'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OriginalImage extends StatelessWidget {
  const _OriginalImage({required this.path});
  final String path;

  Widget _image(int cacheWidth) => Image.file(
    File(path),
    cacheWidth: cacheWidth,
    fit: BoxFit.contain,
    errorBuilder: (_, error, stackTrace) => const Center(
      child: Text('Original image unavailable.', textAlign: TextAlign.center),
    ),
  );

  Future<void> _view(BuildContext context) => showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: SizedBox(
          height: MediaQuery.sizeOf(dialogContext).height * 0.72,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Original image',
                        style: Theme.of(dialogContext).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close image',
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: Center(child: _image(2200)),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Original image', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Container(
          height: 210,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppTheme.controlRadius),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: _image(850),
        ),
        OutlinedButton.icon(
          onPressed: () => _view(context),
          icon: const Icon(Icons.zoom_in),
          label: const Text('View full image'),
        ),
      ],
    );
  }
}

class _SavedDocumentSummary extends StatelessWidget {
  const _SavedDocumentSummary({required this.document});
  final Document document;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final measured = hasInferenceMeasurement(document);
    final language =
        document.languageCode == 'und' || document.languageCode.isEmpty
        ? 'Unknown'
        : document.languageCode;
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(document.createdAt.toLocal());
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Document details', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text('Created: $date'),
          if (measured) ...[
            Text('Detected language: $language'),
            Text('AI processing time: ${document.inferenceTimeMs} ms'),
            if (document.imageLocalPath.isEmpty)
              const Text('Original image unavailable.'),
          ] else ...[
            const Text('Manual entry'),
            const Text('AI processing time: Not measured'),
          ],
        ],
      ),
    );
  }
}
