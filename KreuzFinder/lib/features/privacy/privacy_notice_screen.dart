import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/providers.dart';

const privacyNoticeVersion = '1.3';

class PrivacyNoticeScreen extends ConsumerStatefulWidget {
  const PrivacyNoticeScreen({super.key, this.previewOnly = false});

  final bool previewOnly;

  @override
  ConsumerState<PrivacyNoticeScreen> createState() =>
      _PrivacyNoticeScreenState();
}

class _PrivacyNoticeScreenState extends ConsumerState<PrivacyNoticeScreen> {
  bool _hasReadNotice = false;
  bool _isSaving = false;

  Future<void> _signOut() async {
    try {
      await ref.read(appControllerProvider).signOut();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.toString().replaceFirst('Bad state: ', '')),
          ),
        );
      }
    }
  }

  Future<void> _accept() async {
    if (!_hasReadNotice || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      await ref
          .read(appControllerProvider)
          .acceptPrivacyNotice(privacyNoticeVersion);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.toString().replaceFirst('Bad state: ', '')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: widget.previewOnly,
      title: const Text('Datenschutzhinweise'),
      actions: widget.previewOnly
          ? null
          : [
              TextButton.icon(
                onPressed: _signOut,
                icon: const Icon(Icons.logout),
                label: const Text('Abmelden'),
              ),
            ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                children: const [PrivacyNoticeDocument()],
              ),
            ),
            if (widget.previewOnly)
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 12, 24, 20),
                child: Text(
                  'Kehre anschließend zum Registrierungsformular zurück, um die Kenntnisnahme zu bestätigen.',
                ),
              )
            else ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  children: [
                    CheckboxListTile(
                      value: _hasReadNotice,
                      onChanged: _isSaving
                          ? null
                          : (value) =>
                                setState(() => _hasReadNotice = value ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text(
                        'Ich habe die Datenschutzhinweise gelesen und zur Kenntnis genommen.',
                      ),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _hasReadNotice && !_isSaving
                            ? _accept
                            : null,
                        child: _isSaving
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Weiter zur App'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class PrivacyNoticeDocument extends StatelessWidget {
  const PrivacyNoticeDocument({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Datenschutzhinweise für KreuzFinder',
        style: Theme.of(context).textTheme.headlineSmall
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
      Text(
        'Stand: 13. Dezember 2026 · Version $privacyNoticeVersion',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 20),
      const _NoticeSection(
        title: 'Verantwortlicher und Kontakt',
        body:
            'Bernhard Kellerer · kellerer@web.de. '
            'An diese Adresse kannst du Fragen zum Datenschutz richten.',
      ),
      const _NoticeSection(
        title: 'Welche Daten verarbeitet die App?',
        body:
            'Im lokalen Anmeldemodus werden Benutzername, vollständiger Name, '
            'Rolle und ein gesalzener Passwort-Hash lokal gespeichert. Bei '
            'aktivierter Supabase-Anmeldung werden E-Mail-Adresse, '
            'Kontokennung, vollständiger Name und Rolle für Authentifizierung '
            'und Profilanzeige verarbeitet; E-Mail-Adresse und Kontokennung '
            'werden außerdem lokal zur Zuordnung gespeichert. Supabase '
            'verwaltet das Cloud-Passwort. '
            'Zu erfassten Stätten können Titel, Beschreibung, Gemeinde, Zustand, '
            'GPS-Koordinaten, Inschriften, Pflegeangaben, Notizen, Fotos und '
            'Dokumente gespeichert werden. Freitext und hochgeladene Dateien '
            'können personenbezogene Angaben enthalten. Die App speichert '
            'außerdem lokal, wann und welche Version dieser Hinweise du '
            'bestätigt hast.',
      ),
      const _NoticeSection(
        title: 'Speicherung und Zugriff',
        body:
            'Kreuzdaten werden bei aktivierter Supabase-Anmeldung erst nach '
            'deiner manuellen Synchronisierung an das konfigurierte Supabase-'
            'Projekt übertragen. Dabei werden Kreuz-Stammdaten, Standort, '
            'Zustand, Eigentümerkennung und Änderungszeitpunkt gespeichert. '
            'Fotos und Dokumente bleiben grundsätzlich lokal. Wenn du einer '
            'KI-Auswertung zustimmst, werden ausgewählte Fotos zur Analyse an '
            'Google Gemini übermittelt; sie werden dabei nicht in der App '
            'synchronisiert. Vor der ersten '
            'Synchronisierung werden vorhandene lokale Einträge dem angemeldeten '
            'Administrator zugeordnet. Ohne manuelle Synchronisierung bleiben '
            'Kreuzdaten ebenfalls lokal. Wenn die '
            'optionale Supabase-Anmeldung aktiviert ist, werden E-Mail-Adresse, '
            'Kontokennung und angegebener Name zur Anmeldung und Profilanzeige '
            'an das konfigurierte Supabase-Projekt übermittelt. Supabase '
            'verarbeitet diese Authentifizierungsdaten gemäß der Konfiguration '
            'und Region des Projekts. Ohne Supabase-Konfiguration verwendet '
            'die App lokale Konten. Wer Zugriff auf dein Gerät oder '
            'Browserprofil hat, kann unter Umständen auch auf lokale App-Daten '
            'zugreifen.',
      ),
      const _NoticeSection(
        title: 'Standort und Karten',
        body:
            'Der Standort wird nur angefragt, wenn du eine Standortfunktion '
            'nutzt, etwa beim Erfassen oder über „Aktuellen Standort anzeigen“. '
            'Es findet keine Hintergrund-Ortung statt. Für Kartenkacheln '
            'verbindet sich die App mit tile.openstreetmap.org. Dabei erhält '
            'OpenStreetMap deine IP-Adresse und die angefragten Kartenausschnitte. '
            'Wenn du eine externe Navigation startest, werden Start- und '
            'Zielkoordinaten an den aufgerufenen OpenStreetMap-Dienst übergeben. '
            'Für diese Dienste gelten zusätzlich deren eigene Datenschutzhinweise.',
      ),
      const _NoticeSection(
        title: 'Fotos, Dokumente und Exporte',
        body:
            'Fotos und Dokumente werden erst nach deiner Auswahl gespeichert. '
            'GPS-Informationen oder andere Metadaten in Dateien können dabei '
            'enthalten sein. Bei einer bestätigten KI-Auswertung werden die '
            'ausgewählten Fotos an Google Gemini übermittelt. EXIF-GPS-'
            'Koordinaten werden, wenn vorhanden, getrennt davon an OpenStreetMap '
            'Nominatim gesendet, um eine Gemeinde zu ermitteln. Nominatim erhält '
            'keine Fotos. Google und OpenStreetMap verarbeiten die übermittelten '
            'Daten nach ihren eigenen Datenschutzbedingungen. KI-Vorschläge '
            'können falsch sein und sollten geprüft werden. Exporte, Downloads, '
            'geteilte Dateien und QR-Links '
            'verlassen den lokalen App-Speicher, wenn du sie selbst speicherst '
            'oder teilst. Prüfe vor einer Weitergabe, welche Angaben darin '
            'enthalten sind.',
      ),
      const _NoticeSection(
        title: 'Aufbewahrung und Löschung',
        body:
            'Lokale Einträge und Dateien bleiben gespeichert, bis sie in der '
            'App gelöscht werden oder du die lokalen App-/Browserdaten '
            'entfernst. Synchronisierte Kreuze werden beim Löschen in Supabase '
            'als gelöscht markiert, damit die Löschung bei weiteren '
            'Synchronisierungen übernommen wird. '
            'Beim Löschen eines Eintrags werden zugehörige Fotos und Dokumente '
            'in der App ebenfalls entfernt. Browser- und Betriebssystem-Backups '
            'können eigenen Aufbewahrungsregeln unterliegen.',
      ),
      const _NoticeSection(
        title: 'Deine Rechte',
        body:
            'Du kannst dich mit Fragen zu Auskunft, Berichtigung oder Löschung '
            'an den Verantwortlichen wenden. Soweit anwendbar, bestehen außerdem '
            'Rechte auf Einschränkung der Verarbeitung, Datenübertragbarkeit '
            'und Widerspruch. Du kannst dich bei einer zuständigen '
            'Datenschutzaufsichtsbehörde beschweren.',
      ),
      const _NoticeSection(
        title: 'Deine Entscheidung',
        body:
            'Die Bestätigung dokumentiert, dass du diese Hinweise gelesen hast; '
            'sie ist keine pauschale datenschutzrechtliche Einwilligung. Ohne '
            'Bestätigung kannst du die App nicht verwenden. Du kannst dich '
            'abmelden, statt zu bestätigen. Bei lokaler Anmeldung gibt es keine '
            'E-Mail-Passwortwiederherstellung. Bei aktivierter Supabase-Anmeldung '
            'kann die Wiederherstellung per E-Mail angefordert werden.',
      ),
      const SizedBox(height: 8),
      Text(
        'Diese Hinweise beschreiben die derzeitige App-Funktion. Der '
        'Verantwortliche sollte sie vor einer öffentlichen Veröffentlichung '
        'rechtlich prüfen und aktuell halten.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}

class _NoticeSection extends StatelessWidget {
  const _NoticeSection({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(body),
      ],
    ),
  );
}
