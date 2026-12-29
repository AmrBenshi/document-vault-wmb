import 'package:document_vault/main.dart' show vaultApp;
import 'package:document_vault/data/database/app_database.dart';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Create, validate, edit and delete through the vault UI', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Future<void> tap(Finder item) async {
      await tester.ensureVisible(item.last);
      await tester.pumpAndSettle();
      await tester.tap(item.last);
      await tester.pumpAndSettle();
    }

    Future<void> press(String text) => tap(find.text(text));
    await tester.pumpWidget(vaultApp(AppDatabase(NativeDatabase.memory())));
    await tester.pumpAndSettle();
    await press('New document');
    await press('New category');
    await press('Save');
    expect(find.text('Enter a category name.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, 'Research');
    await tap(find.byTooltip('Green'));
    await press('Save');
    await press('Save document');
    expect(find.text('Enter a title.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Signals');
    await tester.enterText(
      find.byType(TextFormField).last,
      'Waves and signals',
    );
    await press('Save document');
    expect(find.text('Signals'), findsOneWidget);
    await press('Signals');
    await tester.enterText(find.byType(TextFormField).first, 'Systems');
    await press('Save document');
    expect(find.text('Systems'), findsOneWidget);
    await tap(find.byIcon(Icons.folder_outlined));
    expect(find.text('1 document'), findsOneWidget);
    await press('Research');
    await tester.enterText(find.byType(TextFormField).last, 'Physics');
    await press('Save');
    await press('New category');
    await tester.enterText(find.byType(TextFormField).last, ' physics ');
    await press('Save');
    expect(find.text('This category already exists.'), findsOneWidget);
    await press('Cancel');
    Future<void> remove() async {
      await tap(find.byTooltip('More actions'));
      await press('Delete');
      await press('Delete');
    }

    await remove();
    expect(
      find.text('Move or delete the linked documents first.'),
      findsOneWidget,
    );
    await tap(find.byIcon(Icons.dashboard_outlined));
    expect(find.text('Physics'), findsOneWidget);
    await remove();
    expect(find.text('Your vault is empty'), findsOneWidget);
    await tap(find.byIcon(Icons.folder_outlined));
    await remove();
    expect(find.text('No categories yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
