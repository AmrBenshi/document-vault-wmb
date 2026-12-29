import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../data/scan_service.dart';
import '../viewmodels/vault_view_model.dart';
import '../viewmodels/app_view_model.dart';
import '../widgets/page_content.dart';
import 'vault_forms.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});
  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  String? status, error;
  Future<void> scan(ImageSource source) async {
    if (status != null) return;
    void progress(String s) {
      if (mounted) setState(() => status = s);
    }

    error = null;
    progress('Opening image…');
    try {
      final file = await ImagePicker().pickImage(source: source);
      if (file == null || !mounted) return;
      final result = await analyzePage(file.path, progress);
      if (!mounted) return;
      final benchmark = result.benchmark;
      if (benchmark != null) {
        await context.read<AppViewModel>().recordBenchmark(benchmark);
      }
      if (!mounted) return;
      final categories = context.read<VaultViewModel>().categories;
      final id = categories
          ?.where(
            (c) => c.title.trim().toLowerCase() == result.topic?.toLowerCase(),
          )
          .firstOrNull
          ?.id;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => DocumentEditorScreen(scan: result, suggestedId: id),
        ),
      );
    } on StateError catch (e) {
      error = e.message.startsWith('No readable')
          ? e.message
          : 'Could not process this page. Try another image.';
    } catch (e) {
      debugPrint('Scan failed: ${e.runtimeType}');
      error = 'Could not scan this image. Check camera access or choose another photo.';
    } finally {
      if (mounted) setState(() => status = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final benchmark = context.watch<AppViewModel>().benchmark;
    return PageContent(
      title: 'AI Scanner',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: CircleAvatar(
              radius: 42,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
              child: const Icon(Icons.document_scanner_outlined, size: 40),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Take a well-lit photo of one page or choose one from your gallery. Your phone processes the image locally.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          if (status != null) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 12),
            Text(status!, textAlign: TextAlign.center),
          ] else ...[
            FilledButton.icon(
              onPressed: () => scan(ImageSource.camera),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Take photo'),
            ),
            OutlinedButton.icon(
              onPressed: () => scan(ImageSource.gallery),
              icon: const Icon(Icons.photo_outlined),
              label: const Text('Choose from gallery'),
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (benchmark != null) ...[
              const Divider(height: 32),
              Text(
                'Last complete scan · ${benchmark.totalMs} ms',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text('OCR: ${benchmark.ocr.latencyMs} ms'),
              Text(
                'Language identification: ${benchmark.language.latencyMs} ms',
              ),
              Text('Classification: ${benchmark.classification.latencyMs} ms'),
            ],
          ],
        ],
      ),
    );
  }
}
