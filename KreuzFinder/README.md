# KreuzFinder

Flutter-App zur lokalen Dokumentation von Feldkreuzen, Flurkreuzen,
Wegekreuzen, Marterln und ähnlichen Denkmälern.

## Starten

```powershell
flutter pub get
flutter run -d chrome
```

Für die optionale Supabase-Initialisierung übergib Projekt-URL und Publishable
Key beim Start, statt sie im Quellcode zu speichern:

```powershell
flutter run -d chrome `
  --dart-define=SUPABASE_URL=https://DEIN-PROJEKT.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=DEIN_PUBLISHABLE_KEY
```

Mit diesen Werten verwendet die App Supabase Auth für Anmeldung und
Registrierung und bietet eine manuelle Synchronisierung der Kreuz-Stammdaten.
Ohne Werte bleibt die bisherige lokale Anmeldung aktiv. Fotos und Dokumente
bleiben lokal; ihr Cloud-Upload ist noch nicht enthalten. Verwende niemals den
Service-Role-Key in der App.

Für E-Mail-Bestätigungen und Passwort-Reset müssen die Webadressen der App in
Supabase unter **Authentication → URL Configuration → Redirect URLs**
freigegeben sein. Der Bestätigungslink führt zurück zur App; danach kann sich
der Benutzer anmelden. Die App unterstützt außerdem das Festlegen eines neuen
Passworts über den Reset-Link.

### Supabase-Schema einrichten

Das SQL-Schema und die RLS-Regeln liegen in
[supabase/migrations/20261212124000_initial_cloud_schema.sql](./supabase/migrations/20261212124000_initial_cloud_schema.sql).
Führe die Datei im Supabase-Dashboard unter **SQL Editor** für das richtige
Projekt aus. Die Migration erstellt Profile, Gemeinden, Zustände, Kreuze,
Fotos, Dokumente, Änderungsverlauf und den privaten Storage-Bucket
`cross-media`.

Neue Supabase-Auth-Konten erhalten automatisch ein Profil mit der Rolle
`user`; bereits vorhandene Auth-Konten werden beim Ausführen der Migration
ebenfalls ergänzt. Falls du die Migration vor der Profil-Ergänzung bereits
ausgeführt hast, führe die aktualisierte SQL-Datei erneut aus. Danach kann ein
Administrator die Rolle ausschließlich im SQL Editor vergeben:

```sql
UPDATE public.profiles
SET role = 'admin'
WHERE id = (
  SELECT id FROM auth.users WHERE email = 'DEINE-ANMELDE-ADRESSE'
);
```

Die RLS-Regeln erlauben angemeldeten Konten, Kreuze und Medien zu lesen.
Anlegen und bearbeiten dürfen sie nur eigene Einträge; Administratoren dürfen
alle Einträge verwalten. Kreuze werden über `deleted_at` zum Löschen markiert;
hartes Löschen ist für angemeldete Konten gesperrt. Die Migration richtet das
Backend ein. Die App verwendet Supabase Auth, wenn sie mit den Projektwerten
gestartet wird. Im Konto-Bereich kann **Kreuze jetzt synchronisieren** manuell
ausgeführt werden. Die Synchronisierung überträgt Stammdaten, Standort und
Zustand, nicht aber Fotos oder Dokumente. Der zuletzt gespeicherte
Änderungszeitpunkt gewinnt; Löschungen werden als Tombstones übertragen.
Vorhandene lokale, noch nicht zugeordnete Kreuze kann nur ein Administrator
erstmals importieren; dabei werden sie diesem Cloud-Konto zugeordnet. Bereits
zugeordnete Datensätze behalten ihren Eigentümer.

Der Web-Build kann mit `flutter build web` erzeugt und der Inhalt von
`build/web/` auf einem HTTPS-Webserver bereitgestellt werden. Der Webserver
muss unbekannte Pfade wie `/cross/{id}` auf `index.html` zurückführen, damit
QR-Deep-Links direkt geöffnet werden können. Für lokale
Android- und iOS-Entwicklung verwende `flutter run` mit einem verbundenen
Gerät oder Emulator. iOS-Builds benötigen macOS und Xcode.

### Web-App mit Netlify veröffentlichen

Supabase stellt für dieses Projekt das Backend bereit, hostet aber nicht die
Flutter-Weboberfläche. Für eine öffentliche Web-Adresse kann der Web-Build
manuell oder automatisch bei Netlify veröffentlicht werden. Die Datei `web/_redirects` sorgt
dafür, dass direkte App-Routen wie `/cross/123` auf die Flutter-App
zurückgeführt werden.

1. Führe im Projektordner dieses Skript aus. Die Ausführungsrichtlinie gilt
   dabei nur für den gestarteten PowerShell-Prozess und wird nicht dauerhaft
   geändert:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\build_web.ps1
   ```

   Das Skript baut die App mit der Supabase-Projekt-URL, dem Publishable Key
   und der Netlify-Adresse. Der Publishable Key ist für Client-Apps vorgesehen;
   verwende niemals einen Secret- oder Service-Role-Key. Bei Schlüsselrotation
   kannst du den Wert in `build_web.ps1` aktualisieren.

2. Öffne in Netlify das Projekt für
   [kreuzfinder.netlify.app](https://kreuzfinder.netlify.app). In der
   Projektübersicht ziehst du unter **Production deploys** den Ordner
   `build/web/` in den Drop-Bereich. Damit wird die bestehende Site aktualisiert.
   Der allgemeine [Netlify Drop](https://app.netlify.com/drop) kann stattdessen
   eine neue Site anlegen.
3. Trage die Site-Adresse in Supabase unter **Authentication → URL
   Configuration** als **Site URL** und erlaubte **Redirect URL** ein.

Wenn sich der Netlify-Site-Name ändert, passe `$siteName` in
`build_web.ps1` an, erstelle den Build erneut und veröffentliche den Inhalt von
`build/web/`, damit die QR-Links auf die richtige Adresse zeigen.

### Automatische Deploys aus Git

Die Netlify-Konfiguration liegt in `../netlify.toml`. Sie verwendet
`KreuzFinder/` als Basisverzeichnis und veröffentlicht `build/web/`. Verbinde
das GitHub-Repository `bmkellerer/KreuzFinder` in Netlify mit dem Branch `main`
und hinterlege unter den Umgebungsvariablen der Site:

- `SUPABASE_URL`: `https://rtlyzuqrkhtrsmawadmi.supabase.co`
- `SUPABASE_PUBLISHABLE_KEY`: der aktive Publishable Key aus Supabase
- `KREUZFINDER_BASE_URL`: `https://kreuzfinder.netlify.app`

Netlify installiert Flutter 3.50.3 über `netlify-build.sh`, baut die Web-App
und veröffentlicht sie nach jedem Push. Der Build benötigt beim ersten Lauf
einen großen Flutter-SDK-Download; spätere Builds verwenden den Netlify-Cache.
Der Publishable Key ist für Client-Apps vorgesehen. Verwende niemals einen
Secret- oder Service-Role-Key.

Die Web-Version speichert SQLite-Daten mit SQLite/WebAssembly in IndexedDB;
Fotos und historische Dokumente liegen separat in IndexedDB. Browserdaten sind an Browserprofil und
Web-Origin gebunden. Das Löschen der Website-Daten entfernt auch die lokalen
App-Daten. GPS und Kamera benötigen Browserfreigaben; GPS verlangt im
Produktivbetrieb HTTPS. OpenStreetMap-Kartenkacheln benötigen eine
Internetverbindung.

## Erweiterte Kreuzangaben

Einträge können zusätzlich Baujahr, Material (Holz, Stein oder Metall),
Inschrift, Eigentümer/Pflegeperson und das Datum der letzten Renovierung
enthalten. Historische Belege lassen sich als PDF, Word-, Text- oder Bilddatei
anhängen. Diese Dateien bleiben lokal auf dem Gerät beziehungsweise im
Browserprofil; beim Löschen eines Eintrags werden zugehörige Anhänge entfernt.

Im Detail kann ein QR-Code erzeugt und als PNG gespeichert/geteilt werden. Er
öffnet die Detailroute `/cross/{id}` der Webanwendung. Die Basis-URL wird per
`--dart-define=KREUZFINDER_BASE_URL=https://deine-domain.de` konfiguriert; die
Standarddomain ist ein Platzhalter. Für die aktuell gefilterten Einträge
stehen CSV-, JSON-, GPX- und OSM-XML-Exporte zur Verfügung. OSM-XML ist zur
manuellen Prüfung und Weiterverarbeitung in JOSM gedacht. Es erfolgt kein
direkter Upload zu OpenStreetMap; als entfernt markierte Kreuze sowie Eigentümer- und
Pflegepersonenangaben werden nicht exportiert. Vor einer Veröffentlichung
müssen Standort, mögliche Duplikate und Nutzungsrechte geprüft werden.

## Anmelden

Ohne Supabase-Konfiguration legt die lokale Datenbank beim ersten Start das
Administratorkonto `admin` an. Das Standardpasswort lautet `Admin123!` und
sollte geändert werden. In diesem Modus meldest du dich mit Benutzername und
Passwort an; lokale Konten und Passwörter werden nicht zu Supabase übertragen.

Mit Supabase-Konfiguration meldest du dich mit E-Mail-Adresse und Passwort an.
Neue Konten werden über Supabase Auth erstellt; ihre Rolle kommt aus
`public.profiles`. Administratorrollen werden ausschließlich im Supabase
Dashboard vergeben. Lokale App-Konten und Supabase-Konten sind getrennte
Konten.

In beiden Modi müssen Nutzer vor der App-Verwendung die versionierten
Datenschutzhinweise lesen und bestätigen. Die Hinweise sind keine pauschale
datenschutzrechtliche Einwilligung; Betreiberangaben, Verarbeitungszwecke,
Supabase-Projektregion und externe Kartendienste müssen vor einer öffentlichen
Bereitstellung aktuell gehalten und rechtlich geprüft werden.

Im lokalen Modus können Administratoren weitere Konten und Rollen verwalten.
Im Supabase-Modus werden Rollen im Dashboard verwaltet. Passwörter werden im
lokalen Modus mit Zufallssalt und PBKDF2-HMAC-SHA256 geschützt; Supabase Auth
verwaltet Cloud-Passwörter.

Die bisherige lokale Anmeldung ersetzt keine serverseitige Authentifizierung.
Wer Zugriff auf das Gerät oder Browserprofil hat, kann lokale Datenbank und
Fotos weiterhin direkt verwenden.

### Lokales Standardkonto

Über „Registrieren“ können sich neue Anwender selbst ein Konto mit der Rolle
„Benutzer“ anlegen. Administratoren können weitere Konten und Rollen verwalten
und Passwörter zurücksetzen. Passwörter müssen mindestens 8 Zeichen lang sein
und werden mit einem Zufallssalt sowie PBKDF2-HMAC-SHA256 gespeichert.
„Passwort vergessen?“ verweist im lokalen Modus auf den Administrator dieser
Installation; ein E-Mail-Reset ist dort nicht verfügbar.

## Daten und Architektur

- Mobil: SQLite-Datei im App-Support-Verzeichnis des Betriebssystems
- Mobil: Fotos im App-Support-Verzeichnis `appdata/photos/`, mit UUID und Zeitstempel
- Web: SQLite/WASM und Fotos persistent in IndexedDB
- Web: historische Dokumente ebenfalls in IndexedDB
- `domain/`: Entitäten und Repository-Verträge
- `data/`: SQLite-Schema, SQLite-Datenquelle und Repository-Adapter
- `core/services/`: GPS und lokaler Fotospeicher
- `state/`: Riverpod-gebundener App-Zustand und Berechtigungsregeln
- `features/`: Anmelde-, Listen-, Karten-, Detail-, Bearbeitungs- und Admin-UI

Das Repository delegiert an die SQLite-Datenquelle; Oberfläche und State
Management greifen nicht direkt auf SQLite zu. Die Fotospeicher-Schnittstelle
trennt zusätzlich plattformspezifische Speicherung ab. Die Statistikansicht
fasst Einträge nach Gemeinde, Zustand, Typ und Benutzer zusammen.
Fotos und Dokumente werden noch nicht mit Supabase synchronisiert; der private
Bucket `cross-media` ist für den späteren Datei-Upload vorbereitet.

## Tests

```powershell
flutter analyze
flutter test
```
