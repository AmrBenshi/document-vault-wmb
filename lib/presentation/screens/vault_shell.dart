import 'scanner.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../viewmodels/app_view_model.dart';
import 'vault_pages.dart';

class VaultShell extends StatelessWidget {
  const VaultShell({super.key});

  static const _items = [
    ('Dashboard', Icons.dashboard_outlined, DashboardScreen()),
    ('Scan', Icons.document_scanner_outlined, ScannerScreen()),
    ('Categories', Icons.folder_outlined, CategoriesScreen()),
    ('Settings', Icons.settings_outlined, SettingsScreen()),
  ];

  @override
  Widget build(BuildContext context) {
    final tab = context.select((AppViewModel vm) => vm.tab);
    final width = MediaQuery.sizeOf(context).width;
    final wide =
        width >= AppTheme.wide && MediaQuery.sizeOf(context).height >= 500;
    final compact =
        width < 440 || MediaQuery.textScalerOf(context).scale(14) > 17;
    final scheme = Theme.of(context).colorScheme;
    void select(int index) =>
        context.read<AppViewModel>().selectTab(VaultTab.values[index]);

    Widget page = _items[tab.index].$3;
    if (!MediaQuery.disableAnimationsOf(context)) {
      page = page.animate(key: ValueKey(tab)).fadeIn(duration: AppTheme.motion);
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.auto_stories_rounded, color: scheme.primary),
            const SizedBox(width: 10),
            const Expanded(
              child: FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Text(
                  'Document Vault',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Row(
          children: [
            if (wide)
              NavigationRail(
                selectedIndex: tab.index,
                onDestinationSelected: select,
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final item in _items)
                    NavigationRailDestination(
                      icon: Icon(item.$2),
                      label: Text(item.$1),
                    ),
                ],
              ),
            Expanded(child: page),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: tab.index,
              onDestinationSelected: select,
              labelBehavior: compact
                  ? NavigationDestinationLabelBehavior.alwaysHide
                  : NavigationDestinationLabelBehavior.alwaysShow,
              destinations: [
                for (final item in _items)
                  NavigationDestination(
                    icon: Icon(item.$2),
                    label: item.$1,
                    tooltip: item.$1,
                  ),
              ],
            ),
    );
  }
}
