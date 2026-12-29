enum AiStage { ocr, language, classification }

class StageMeasurement {
  const StageMeasurement({
    required this.latencyMs,
    this.beforePssKiB,
    this.activePssKiB,
  });

  final int latencyMs;
  final int? beforePssKiB, activePssKiB;

  int? get deltaPssKiB => beforePssKiB == null || activePssKiB == null
      ? null
      : activePssKiB! - beforePssKiB!;

  Map<String, Object?> toJson() => {
    'latencyMs': latencyMs,
    'beforePssKiB': beforePssKiB,
    'activePssKiB': activePssKiB,
  };

  factory StageMeasurement.fromJson(Map<String, dynamic> data) {
    final latency = data['latencyMs'] as int;
    final before = data['beforePssKiB'] as int?;
    final active = data['activePssKiB'] as int?;
    if (latency < 0 || (before ?? 0) < 0 || (active ?? 0) < 0) {
      throw const FormatException('Invalid benchmark measurement.');
    }
    return StageMeasurement(
      latencyMs: latency,
      beforePssKiB: before,
      activePssKiB: active,
    );
  }
}

class PipelineBenchmark {
  const PipelineBenchmark({
    required this.measuredAt,
    required this.ocr,
    required this.language,
    required this.classification,
  });

  final DateTime measuredAt;
  final StageMeasurement ocr, language, classification;

  int get totalMs =>
      ocr.latencyMs + language.latencyMs + classification.latencyMs;

  StageMeasurement forStage(AiStage stage) => switch (stage) {
    AiStage.ocr => ocr,
    AiStage.language => language,
    AiStage.classification => classification,
  };

  Map<String, Object> toJson() => {
    'measuredAt': measuredAt.toUtc().toIso8601String(),
    for (final stage in AiStage.values) stage.name: forStage(stage).toJson(),
  };

  factory PipelineBenchmark.fromJson(Map<String, dynamic> data) =>
      PipelineBenchmark(
        measuredAt: DateTime.parse(data['measuredAt'] as String).toLocal(),
        ocr: StageMeasurement.fromJson(
          (data['ocr'] as Map).cast<String, dynamic>(),
        ),
        language: StageMeasurement.fromJson(
          (data['language'] as Map).cast<String, dynamic>(),
        ),
        classification: StageMeasurement.fromJson(
          (data['classification'] as Map).cast<String, dynamic>(),
        ),
      );
}
