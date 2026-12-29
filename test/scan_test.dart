import 'package:document_vault/data/scan_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Only a unique positive score suggests a topic', () {
    const labels = ['Physics', 'Medicine'];
    expect(bestTopic([0, 0], labels), isNull);
    expect(bestTopic([3, 3], labels), isNull);
    expect(bestTopic([2, 5], labels), 'Medicine');
  });
  test('Stage durations are added without rounding', () {
    const result = ScanResult('page', 'text', 'en', 0.95, 'Physics', 40, 8, 2);
    expect(result.total, 50);
  });
}
