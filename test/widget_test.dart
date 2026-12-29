import 'package:document_vault/main.dart' show vaultApp;
import 'package:document_vault/data/database/app_database.dart';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in const [
    Size(320, 568),
    Size(390, 844),
    Size(844, 390),
    Size(800, 1024),
  ]) {
    testWidgets('Navigation and appearance at $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder.first);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        await tester.tap(finder.first);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tester.pumpWidget(vaultApp(AppDatabase(NativeDatabase.memory())));
      await tester.pumpAndSettle();
      expect(find.text('Your vault is empty'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.byType(Scaffold))),
        TextDirection.ltr,
      );
      await tap(find.text('Open scanner'));
      expect(find.text('AI Scanner'), findsOneWidget);
      expect(find.text('Take photo'), findsOneWidget);
      expect(find.text('Choose from gallery'), findsOneWidget);
      await tap(find.byIcon(Icons.folder_outlined));
      expect(find.text('No categories yet'), findsOneWidget);
      await tap(find.byIcon(Icons.settings_outlined));
      expect(find.text('AI Benchmark & Settings'), findsOneWidget);
      await tap(find.byType(Switch));
      expect(
        Theme.of(tester.element(find.byType(Switch))).brightness,
        Brightness.dark,
      );
      await tap(find.byIcon(Icons.dashboard_outlined));
      expect(find.text('Your vault is empty'), findsOneWidget);
      await tap(find.byIcon(Icons.settings_outlined));
      await tap(find.byType(Switch));
      expect(
        Theme.of(tester.element(find.byType(Switch))).brightness,
        Brightness.light,
      );
    });
  }
}
