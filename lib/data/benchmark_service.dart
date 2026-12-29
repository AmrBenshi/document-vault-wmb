import 'package:flutter/services.dart';

import '../domain/benchmark.dart';

class BenchmarkService {
  const BenchmarkService();

  static const channel = MethodChannel('document_vault/benchmark');

  /// Android's whole-process proportional set size (PSS), not model-only RAM.
  Future<int?> samplePssKiB() async {
    try {
      final pss = await channel.invokeMethod<int>('processPssKiB');
      return pss != null && pss > 0 ? pss : null;
    } catch (_) {
      return null;
    }
  }

  /// Uncompressed model-asset bytes. No SDK code or runtime libraries counted.
  Future<Map<AiStage, int?>> modelAssetSizes() async {
    Map<String, int>? native;
    try {
      native = await channel.invokeMapMethod<String, int>('modelAssetSizes');
    } catch (_) {
      // Unknown sizes remain unavailable rather than showing estimates.
    }
    int? classifier;
    try {
      classifier = (await rootBundle.load('assets/topics.tflite'))
          .lengthInBytes;
    } catch (_) {
      // The classifier asset may be unavailable in an invalid installation.
    }
    return {
      AiStage.ocr: native?['ocr'],
      AiStage.language: native?['language'],
      AiStage.classification: classifier,
    };
  }
}
