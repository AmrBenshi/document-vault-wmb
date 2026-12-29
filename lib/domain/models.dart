typedef Category = ({
  String id,
  String title,
  String colorHex,
  DateTime createdAt,
  DateTime updatedAt,
  bool isSynced,
  bool isDeleted,
});

typedef Document = ({
  String id,
  String categoryId,
  String title,
  String extractedText,
  String languageCode,
  String imageLocalPath,
  int inferenceTimeMs,
  DateTime createdAt,
  DateTime updatedAt,
  bool isSynced,
  bool isDeleted,
});

typedef DocumentInput = ({
  String categoryId,
  String title,
  String extractedText,
  String languageCode,
  String imageLocalPath,
  int inferenceTimeMs,
});

// Manual entries have an empty image path and no recorded AI latency.
bool hasInferenceMeasurement(Document document) =>
    document.imageLocalPath.isNotEmpty || document.inferenceTimeMs > 0;

typedef DashboardStatistics = ({
  int documentCount,
  int categoryCount,
  int scanCount,
  double? averageInferenceMs,
});
