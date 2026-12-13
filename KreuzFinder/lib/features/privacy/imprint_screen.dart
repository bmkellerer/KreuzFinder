import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class ImprintScreen extends StatelessWidget {
  const ImprintScreen({super.key});

  static const _email = 'kellerer@web.de';

  Future<void> _contact(BuildContext context) async {
    try {
      final opened = await launchUrl(Uri(scheme: 'mailto', path: _email));
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Die E-Mail-App konnte nicht geöffnet werden.'),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('E-Mail konnte nicht geöffnet werden: $error'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Impressum')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'KreuzFinder',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            const Text(
              'Verantwortlich ist ein ehrenamtliches Team rund um das Projekt '
              'KreuzFinder.',
            ),
            const SizedBox(height: 24),
            Text(
              'Administration',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text('Bernhard Kellerer'),
            const SizedBox(height: 16),
            Text('Kontakt', style: Theme.of(context).textTheme.titleMedium),
            TextButton.icon(
              onPressed: () => _contact(context),
              icon: const Icon(Icons.email_outlined),
              label: const Text(_email),
            ),
          ],
        ),
      ),
    ),
  );
}
