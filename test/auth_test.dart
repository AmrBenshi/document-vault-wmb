import 'package:document_vault/data/auth_repository.dart';
import 'package:document_vault/data/database/app_database.dart';
import 'package:document_vault/main.dart' show vaultApp;
import 'package:document_vault/presentation/viewmodels/session_view_model.dart';
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Session token is stored through secure storage and removed on logout',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final store = SecureSessionStore();
      await store.save('account-a', 'test-id-token');
      expect(await store.read(), (uid: 'account-a', token: 'test-id-token'));
      await store.save('account-b', 'other-test-id-token');
      expect(await store.read(), (
        uid: 'account-b',
        token: 'other-test-id-token',
      ));
      await store.clear();
      expect(await store.read(), isNull);
    },
  );

  testWidgets('Unconfigured Firebase keeps the local vault usable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => SessionViewModel(null),
        child: vaultApp(AppDatabase(NativeDatabase.memory())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Your vault is empty'), findsOneWidget);
    await tester.ensureVisible(find.byIcon(Icons.settings_outlined));
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Firebase setup required'), findsOneWidget);
    expect(find.text('Sign in or register'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
