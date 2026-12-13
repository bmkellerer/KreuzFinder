import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/providers.dart';
import '../map/cross_map_screen.dart';
import '../users/user_management_screen.dart';
import '../crosses/cross_editor_screen.dart';
import '../crosses/cross_list_screen.dart';
import '../privacy/imprint_screen.dart';
import '../statistics/statistics_screen.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser!;
    final isWideLayout = MediaQuery.sizeOf(context).width >= 900;
    final destinations = <NavigationDestination>[
      const NavigationDestination(
        icon: Icon(Icons.list_alt_outlined),
        selectedIcon: Icon(Icons.list_alt),
        label: 'Kreuze',
      ),
      const NavigationDestination(
        icon: Icon(Icons.map_outlined),
        selectedIcon: Icon(Icons.map),
        label: 'Karte',
      ),
      const NavigationDestination(
        icon: Icon(Icons.bar_chart_outlined),
        selectedIcon: Icon(Icons.bar_chart),
        label: 'Statistik',
      ),
      if (user.isAdmin && !controller.isCloudAuthEnabled)
        const NavigationDestination(
          icon: Icon(Icons.manage_accounts_outlined),
          selectedIcon: Icon(Icons.manage_accounts),
          label: 'Benutzer',
        ),
      const NavigationDestination(
        icon: Icon(Icons.person_outline),
        selectedIcon: Icon(Icons.person),
        label: 'Konto',
      ),
    ];
    final pages = <Widget>[
      const CrossListScreen(),
      const CrossMapScreen(),
      const StatisticsScreen(),
      if (user.isAdmin && !controller.isCloudAuthEnabled)
        const UserManagementScreen(),
      const _AccountScreen(),
    ];
    if (_selectedIndex >= pages.length) _selectedIndex = 0;
    final selectedIndex = _selectedIndex;

    return Scaffold(
      body: SafeArea(
        child: isWideLayout
            ? Row(
                children: [
                  NavigationRail(
                    selectedIndex: selectedIndex,
                    labelType: NavigationRailLabelType.all,
                    onDestinationSelected: (index) {
                      setState(() => _selectedIndex = index);
                    },
                    destinations: [
                      for (final destination in destinations)
                        NavigationRailDestination(
                          icon: destination.icon,
                          selectedIcon: destination.selectedIcon,
                          label: Text(destination.label),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: pages[selectedIndex]),
                ],
              )
            : pages[selectedIndex],
      ),
      floatingActionButton: selectedIndex == 0
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CrossEditorScreen(),
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Kreuz erfassen'),
            )
          : null,
      bottomNavigationBar: isWideLayout
          ? null
          : NavigationBar(
              selectedIndex: selectedIndex,
              destinations: destinations,
              onDestinationSelected: (index) {
                setState(() => _selectedIndex = index);
              },
            ),
    );
  }
}

class _AccountScreen extends ConsumerWidget {
  const _AccountScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final user = controller.currentUser!;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Konto', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 20),
        Card(
          child: ListTile(
            leading: CircleAvatar(child: Text(user.fullName.characters.first)),
            title: Text(user.fullName),
            subtitle: Text(
              '${user.email ?? '@${user.username}'} · '
              '${user.isAdmin ? 'Administrator' : 'Benutzer'}',
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: Icon(
              controller.isCloudAuthEnabled
                  ? Icons.cloud_outlined
                  : Icons.phone_android,
            ),
            title: Text(
              controller.isCloudAuthEnabled
                  ? 'Supabase-Anmeldung'
                  : 'Lokale Datenspeicherung',
            ),
            subtitle: Text(
              controller.isCloudAuthEnabled
                  ? 'Konten und Kreuze werden mit Supabase synchronisiert. Fotos und Dokumente bleiben vorerst lokal.'
                  : 'Einträge und Fotos bleiben auf diesem Gerät. Es gibt keine Cloud-Sicherung.',
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Impressum'),
            subtitle: const Text('Projektverantwortliche und Kontakt'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ImprintScreen()),
            ),
          ),
        ),
        if (controller.isCloudAuthEnabled) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: controller.isSyncing
                ? null
                : () async {
                    try {
                      final count = await ref
                          .read(appControllerProvider)
                          .syncCloudCrosses();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              '$count Cloud-Kreuze synchronisiert.',
                            ),
                          ),
                        );
                      }
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              error.toString().replaceFirst('Bad state: ', ''),
                            ),
                          ),
                        );
                      }
                    }
                  },
            icon: controller.isSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
            label: Text(
              controller.isSyncing
                  ? 'Synchronisiere …'
                  : 'Kreuze jetzt synchronisieren',
            ),
          ),
          if (controller.lastCloudSyncAt != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Zuletzt synchronisiert: '
                '${DateFormat('dd.MM.yyyy HH:mm').format(controller.lastCloudSyncAt!)}',
                textAlign: TextAlign.center,
              ),
            ),
        ],
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await ref.read(appControllerProvider).signOut();
            } catch (error) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      error.toString().replaceFirst('Bad state: ', ''),
                    ),
                  ),
                );
              }
            }
          },
          icon: const Icon(Icons.logout),
          label: const Text('Abmelden'),
        ),
      ],
    );
  }
}
