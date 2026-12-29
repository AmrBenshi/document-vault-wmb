import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:flutter_litert/flutter_litert.dart';
import 'package:uuid/uuid.dart';

import '../domain/benchmark.dart';
import 'benchmark_service.dart';

class ScanResult {
  final String path, text, language;
  final String? topic;
  final double? confidence;
  final int ocrMs, languageMs, topicMs;
  final PipelineBenchmark? benchmark;
  const ScanResult(
    this.path,
    this.text,
    this.language,
    this.confidence,
    this.topic,
    this.ocrMs,
    this.languageMs,
    this.topicMs, {
    this.benchmark,
  });
  int get total => ocrMs + languageMs + topicMs;
  Future<File> persist() async {
    final root = await const MethodChannel('document_vault/storage')
        .invokeMethod<String>('databaseDirectory');
    if (root == null) throw const FileSystemException();
    final directory = await Directory('$root/pages').create(recursive: true);
    return File(path).copy('${directory.path}/${const Uuid().v4()}.img');
  }
}

String? bestTopic(List<int> scores, List<String> labels) {
  final top = scores.reduce((a, b) => a > b ? a : b);
  if (top <= 0 || scores.indexOf(top) != scores.lastIndexOf(top)) return null;
  return labels[scores.indexOf(top)];
}

Future<String?> classify(
  String text, {
  Future<void> Function()? sampleWhileActive,
}) async {
  final data = jsonDecode(
    await rootBundle.loadString('assets/topics.json'),
  ) as Map<String, dynamic>;
  final words = (data['words'] as List).cast<String>();
  final labels = (data['labels'] as List).cast<String>();
  final tokens = RegExp('[a-z]+')
      .allMatches(text.toLowerCase())
      .map((m) => m[0])
      .toSet();
  final input = Int8List.fromList([
    for (final word in words) tokens.contains(word) ? 1 : 0,
  ]);
  final interpreter = await Interpreter.fromAsset('assets/topics.tflite');
  try {
    interpreter.getInputTensor(0).setTo(input.buffer);
    interpreter.invoke();
    await sampleWhileActive?.call();
    return bestTopic(
      Int8List.fromList(interpreter.getOutputTensor(0).data),
      labels,
    );
  } finally {
    interpreter.close();
  }
}

/// Measure the work itself, excluding time spent collecting PSS samples.
Future<({T value, StageMeasurement measurement})> measureStage<T>(
  Future<T> Function(Future<void> Function() sampleWhileActive) operation, {
  BenchmarkService service = const BenchmarkService(),
}) async {
  final before = await service.samplePssKiB();
  int? active;
  final clock = Stopwatch()..start();
  final value = await operation(() async {
    clock.stop();
    try {
      active = await service.samplePssKiB();
    } finally {
      clock.start();
    }
  });
  clock.stop();
  return (
    value: value,
    measurement: StageMeasurement(
      latencyMs: clock.elapsedMilliseconds,
      beforePssKiB: before,
      activePssKiB: active,
    ),
  );
}

Future<ScanResult> analyzePage(
  String path,
  void Function(String) status,
) async {
  status('Reading text…');
  final ocr = await measureStage((sample) async {
    final reader = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final text = (await reader.processImage(InputImage.fromFilePath(path)))
          .text
          .trim();
      if (text.isEmpty) {
        throw StateError(
          'No readable text found. Try a sharper photo with Latin-script text.',
        );
      }
      await sample();
      return text;
    } finally {
      await reader.close();
    }
  });
  final text = ocr.value;

  status('Identifying language…');
  final language = await measureStage((sample) async {
    final identifier = LanguageIdentifier(confidenceThreshold: 0.1);
    String tag = 'und';
    double? confidence;
    try {
      for (final guess in await identifier.identifyPossibleLanguages(text)) {
        if (guess.confidence > (confidence ?? 0)) {
          tag = guess.languageTag;
          confidence = guess.confidence;
        }
      }
      await sample();
      return (tag: tag, confidence: tag == 'und' ? null : confidence);
    } finally {
      await identifier.close();
    }
  });

  status('Classifying document…');
  final topic = await measureStage(
    (sample) => classify(text, sampleWhileActive: sample),
  );
  final benchmark = PipelineBenchmark(
    measuredAt: DateTime.now(),
    ocr: ocr.measurement,
    language: language.measurement,
    classification: topic.measurement,
  );
  return ScanResult(
    path,
    text,
    language.value.tag,
    language.value.confidence,
    topic.value,
    benchmark.ocr.latencyMs,
    benchmark.language.latencyMs,
    benchmark.classification.latencyMs,
    benchmark: benchmark,
  );
}
