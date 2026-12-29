import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/app_theme.dart';
import 'data/settings_repository.dart';
import 'presentation/screens/vault_shell.dart';
import 'presentation/viewmodels/app_view_model.dart';

class DocumentVaultApp extends StatelessWidget {
  const DocumentVaultApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) =>
          AppViewModel(context.read<SettingsRepository?>())..loadModelSizes(),
      child: Builder(
        builder: (context) => MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Document Vault & Smart Research',
          locale: const Locale('en'),
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: context.select((AppViewModel model) => model.themeMode),
          home: const VaultShell(),
        ),
      ),
    );
  }
}
