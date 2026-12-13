import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:material_ui/material_ui.dart';

/// Gemeinsame Bausteine der Seiten (Schlüssel und Texte nach tasks.md,
/// "UI-Konventionen der Seiten-Tests"). Texte sind fest Deutsch; eine
/// Lokalisierung gibt es erst mit REQ-018.

/// Text für fehlende Verbindung (REQ-001 K26, REQ-019 K10, REQ-003 K14).
const String keineVerbindungText =
    'Keine Verbindung. Bitte prüfe deine Internetverbindung und versuche es '
    'erneut.';

/// Rahmen jeder Seite: Titelleiste, Rand, Scrollen (auch bei großer Schrift).
Widget seitenGeruest({
  required String titel,
  required List<Widget> kinder,
  List<Widget> aktionen = const [],
}) {
  return Scaffold(
    appBar: AppBar(title: Text(titel), actions: aktionen),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final k in kinder)
              Padding(padding: const EdgeInsets.only(bottom: 12), child: k),
          ],
        ),
      ),
    ),
  );
}

/// Meldung der Seite (`Key('meldung')`), wird vorgelesen.
Widget meldungsBox(BuildContext context, String text) {
  return Semantics(
    liveRegion: true,
    container: true,
    child: Container(
      key: const Key('meldung'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
      ),
    ),
  );
}

/// Fehlertext unter einem Feld (`Key('fehler-<feld>')`).
Widget feldFehler(BuildContext context, String feld, String? text) {
  if (text == null) return const SizedBox.shrink();
  return Semantics(
    liveRegion: true,
    container: true,
    child: Padding(
      key: Key('fehler-$feld'),
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        text,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );
}

/// Verständlicher Text zu einem Grund der Eingabeprüfung (Backend und App).
String grundText(String feld, String grund) {
  const name =
      'Der Name darf nur Buchstaben, Akzente, Bindestriche, Apostrophe und '
      'Leerzeichen enthalten.';
  switch ((feld, grund)) {
    case ('vorname', 'leer'):
      return 'Bitte gib deinen Vornamen ein.';
    case ('nachname', 'leer'):
      return 'Bitte gib deinen Nachnamen ein.';
    case (_, 'zu_lang'):
      return 'Der Name darf höchstens 100 Zeichen lang sein.';
    case ('vorname' || 'nachname', 'ungueltig'):
      return name;
    case ('email', _):
      return 'Bitte gib eine gültige E-Mail-Adresse ein.';
    case ('mobilnummer', 'nicht_unterstuetzt'):
      return 'Zurzeit werden nur deutsche Mobilfunknummern (015x, 016x, 017x) '
          'unterstützt.';
    case ('mobilnummer', _):
      return 'Bitte gib eine gültige Mobilnummer ein.';
    case ('volljaehrig', _):
      return 'Bitte bestätige, dass du volljährig bist.';
    case ('zustimmungNutzungsbedingungen', _):
      return 'Bitte akzeptiere die Nutzungsbedingungen.';
    case ('zustimmungDatenschutz', _):
      return 'Bitte bestätige, dass du den Datenschutzhinweis zur Kenntnis '
          'genommen hast.';
    default:
      return 'Bitte prüfe diese Angabe.';
  }
}

/// Uhrzeit in der Ortszeit als `HH:mm`.
String uhrzeit(DateTime zeit) {
  final lokal = zeit.toLocal();
  String zwei(int n) => n.toString().padLeft(2, '0');
  return '${zwei(lokal.hour)}:${zwei(lokal.minute)}';
}

/// Text zu einem Fehlercode `warten` (REQ-001 K17, K18, K31): bei der Frist
/// die Sekunden, beim Limit die Uhrzeit.
String wartenText(Map<String, Object?> details, DateTime jetzt) {
  final roh = details['wartenBis'];
  final bis = roh is String ? DateTime.tryParse(roh) : null;
  final kanal = switch (details['kanal']) {
    'sms' => 'SMS',
    'email' => 'E-Mail',
    _ => 'Nachricht',
  };
  if (bis == null) {
    return 'Bitte warte einen Moment, bevor du es noch einmal versuchst.';
  }
  if (details['grund'] == 'limit') {
    return 'Du hast zu viele Nachrichten angefordert ($kanal). Ab '
        '${uhrzeit(bis)} Uhr geht es wieder.';
  }
  final rest = (bis.difference(jetzt).inMilliseconds / 1000).ceil();
  final sekunden = rest < 1 ? 1 : rest;
  return 'Bitte warte noch $sekunden Sekunden, bevor du einen neuen Code '
      'anforderst ($kanal).';
}

/// Allgemeine Meldung zu einem fehlgeschlagenen Aufruf.
String meldungZu(Ergebnis<Object?> e, DateTime jetzt) {
  switch (e) {
    case KeineVerbindung():
      return keineVerbindungText;
    case ApiFehler(:final code, :final details):
      switch (code) {
        case 'warten':
          return wartenText(details, jetzt);
        case 'versand_fehlgeschlagen':
          final kanal = details['kanal'] == 'sms' ? 'per SMS' : 'per E-Mail';
          return 'Der Code konnte nicht $kanal gesendet werden. Bitte '
              'versuche es erneut.';
        case 'nicht_verfuegbar':
          return 'Der Dienst ist gerade nicht erreichbar. Bitte versuche es '
              'später erneut.';
        default:
          return 'Das hat nicht geklappt (Fehler: $code). Bitte versuche es '
              'erneut.';
      }
    case NichtGebunden():
      return 'Dieses Gerät ist nicht mehr angemeldet.';
    case Erfolg():
      return '';
  }
}

/// Liest `details['aktuell']` einer Antwort `zustimmung_veraltet`.
Rechtstexte? rechtstexteAusDetails(Object? roh) {
  Rechtstext? text(Object? t) {
    if (t is Map<String, Object?> &&
        t['version'] is String &&
        t['url'] is String) {
      return Rechtstext(
        version: t['version']! as String,
        url: t['url']! as String,
      );
    }
    return null;
  }

  if (roh is! Map<String, Object?>) return null;
  final nb = text(roh['nutzungsbedingungen']);
  final ds = text(roh['datenschutz']);
  if (nb == null || ds == null) return null;
  return Rechtstexte(nutzungsbedingungen: nb, datenschutz: ds);
}

/// Verdecktes PIN-Feld.
Widget pinFeld({
  required Key schluessel,
  required TextEditingController controller,
  required String beschriftung,
  void Function(String)? onSubmitted,
}) {
  return beschriftet(
    beschriftung,
    TextField(
      key: schluessel,
      controller: controller,
      obscureText: true,
      enableSuggestions: false,
      autocorrect: false,
      keyboardType: TextInputType.number,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(labelText: beschriftung),
    ),
  );
}

/// Gibt einem Eingabefeld die Beschriftung für Screenreader (das Feld selbst
/// meldet die Beschriftung der Dekoration nicht an den Schlüssel-Knoten).
Widget beschriftet(String beschriftung, Widget feld) =>
    Semantics(label: beschriftung, textField: true, child: feld);
