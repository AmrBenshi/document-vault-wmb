import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../domain/benchmark.dart';
import '../viewmodels/app_view_model.dart';

class BenchmarkPanel extends StatelessWidget {
  const BenchmarkPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AppViewModel>();
    final sample = vm.benchmark;
    final theme = Theme.of(context);
    final sizes = vm.modelSizes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('AI performance', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (sample == null)
          Text(
            'No measurements available yet. Scan a page to measure all three stages.',
            style: theme.textTheme.bodyMedium,
          )
        else ...[
          Text(
            'Last complete scan · ${sample.totalMs} ms',
            key: const ValueKey('benchmark-total'),
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            '${MaterialLocalizations.of(context).formatShortDate(sample.measuredAt)} · ${TimeOfDay.fromDateTime(sample.measuredAt).format(context)}',
            style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 16),
        if (sizes == null) ...[
          const Text('Reading bundled model sizes…'),
          const SizedBox(height: 12),
        ],
        for (final stage in AiStage.values) ...[
          _StageCard(
            stage: stage,
            bytes: sizes?[stage],
            measurement: sample?.forStage(stage),
          ),
          const SizedBox(height: 10),
        ],
        Text(
          'Asset size excludes SDK code and native libraries. PSS is whole-app memory sampled before each stage and while the model is active; it is not isolated model RAM or peak memory. A negative change can occur when other memory is released.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _StageCard extends StatelessWidget {
  const _StageCard({
    required this.stage,
    required this.bytes,
    required this.measurement,
  });

  final AiStage stage;
  final int? bytes;
  final StageMeasurement? measurement;

  String get title => switch (stage) {
    AiStage.ocr => 'Text recognition',
    AiStage.language => 'Language identification',
    AiStage.classification => 'Text classification',
  };

  String get technology => switch (stage) {
    AiStage.ocr => 'ML Kit · Latin OCR',
    AiStage.language => 'ML Kit · Language ID',
    AiStage.classification => 'LiteRT · Topic classifier',
  };

  IconData get icon => switch (stage) {
    AiStage.ocr => Icons.document_scanner_outlined,
    AiStage.language => Icons.translate,
    AiStage.classification => Icons.category_outlined,
  };

  String get precision => switch (stage) {
    AiStage.ocr => 'Mixed INT8 / UINT8, INT16 and FP32',
    AiStage.language => 'Mixed INT8 / UINT8 and FP32',
    AiStage.classification => 'INT8',
  };

  String formatBytes(int? value) {
    if (value == null) return 'Unavailable';
    if (value >= 1024 * 1024) {
      return '${(value / (1024 * 1024)).toStringAsFixed(2)} MiB';
    }
    return '${(value / 1024).toStringAsFixed(2)} KiB';
  }

  String formatPss(int? value, {bool signed = false}) {
    if (value == null) return '—';
    return '${signed && value > 0 ? '+' : ''}${(value / 1024).toStringAsFixed(2)} MiB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final latency = measurement?.latencyMs;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        border: Border.all(color: colors.outlineVariant),
        color: colors.surfaceContainerLow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: colors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    Text(technology, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _Metric(label: 'Model assets', value: formatBytes(bytes)),
          _Metric(label: 'Quantization / precision', value: precision),
          _Metric(
            label: 'Last latency',
            value: latency == null ? '—' : '$latency ms',
          ),
          _Metric(
            label: 'PSS before stage',
            value: formatPss(measurement?.beforePssKiB),
          ),
          _Metric(
            label: 'PSS while active',
            value: formatPss(measurement?.activePssKiB),
          ),
          _Metric(
            label: 'PSS change',
            value: formatPss(measurement?.deltaPssKiB, signed: true),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final strong = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 220 ||
              MediaQuery.textScalerOf(context).scale(14) > 18) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: small),
                Text(value, style: strong),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(label, style: small)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(value, textAlign: TextAlign.end, style: strong),
              ),
            ],
          );
        },
      ),
    );
  }
}
