import 'dart:async';

import 'package:digiro/src/konto/biometrie.dart';
import 'package:digiro/src/konto/eingaben.dart';
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/pin_hash.dart';
import 'package:flutter/widgets.dart';

/// Zustand der Sitzung.
sealed class SitzungsZustand {
  const new();
}

/// Kein Konto auf dem Gerät.
final class OhneKonto extends SitzungsZustand {
  /// Erstellt den Zustand.
  const new();
}

/// Selbstsperre wurde ausgelöst, das Backend hat noch nicht bestätigt.
final class SelbstsperreAusstehend extends SitzungsZustand {
  /// Erstellt den Zustand.
  const new();
}

/// Gesperrt, PIN oder Biometrie nötig.
final class Gesperrt extends SitzungsZustand {
  /// Erstellt den Zustand.
  const new();
}

/// Entsperrt; [offline] = Kontodaten aus dem Speicher.
final class Entsperrt extends SitzungsZustand {
  /// Erstellt den Zustand.
  const new({required this.offline});

  /// Ob ohne Verbindung entsperrt wurde.
  final bool offline;
}

/// Hinweis, den die Seiten der Sitzung anzeigen.
enum SitzungsHinweis {
  /// Alle Daten wurden gelöscht (Speicher defekt, 401): "Bitte neu anmelden".
  bitteNeuAnmelden,

  /// Entsperrt ohne Netz: "Keine Verbindung".
  keineVerbindung,

  /// Entsperrt, aber das Backend antwortete mit einem Fehler: "Dienst gerade
  /// nicht erreichbar" (REQ-002 K14).
  dienstNichtErreichbar,

  /// Biometrische Merkmale haben sich geändert (REQ-002 K8): PIN verlangen.
  biometrieGeaendert,
}

/// Ergebnis von [Sitzung.abmelden].
enum AbmeldeErgebnis {
  /// Abgemeldet (204 oder 401), alle Daten sind gelöscht.
  erledigt,

  /// Keine Verbindung; nichts ist erledigt, die Daten bleiben (REQ-003 K14).
  keineVerbindung,

  /// Das Backend hat einen anderen Fehler gemeldet; Daten bleiben.
  fehlgeschlagen,
}

/// Zustand, PIN-Prüfung, Zähler, Selbstsperre und 5-Minuten-Regel.
class Sitzung extends ChangeNotifier {
  /// Erstellt die Sitzung; [jetzt] ist die Uhr.
  new({
    required this.api,
    required this.speicher,
    required this.biometrie,
    required this.jetzt,
  });

  /// Schnittstelle zum Backend.
  final KontoApi api;

  /// Gerätespeicher.
  final Geraetespeicher speicher;

  /// Biometrie.
  final Biometrie biometrie;

  /// Uhr.
  final DateTime Function() jetzt;

  /// Wie lange die App im Hintergrund bleiben darf, ohne zu sperren
  /// (REQ-002 K2, K3).
  static const Duration hintergrundGrenze = Duration(minutes: 5);

  /// Fehlversuche, nach denen die Selbstsperre auslöst (REQ-002 K10).
  static const int maxFehlversuche = 5;

  SitzungsZustand _zustand = const OhneKonto();
  SitzungsHinweis? _hinweis;
  Kontodaten? _kontodaten;
  int _verbleibend = maxFehlversuche;
  DateTime? _hintergrundSeit;
  AppLifecycleListener? _lebenszyklus;
  bool _beschaeftigt = false;

  /// Aktueller Zustand.
  SitzungsZustand get zustand => _zustand;

  /// Aktueller Hinweis für die Seiten, oder null.
  SitzungsHinweis? get hinweis => _hinweis;

  /// Kontodaten, nur im Zustand [Entsperrt] gefüllt (REQ-002 K1).
  Kontodaten? get kontodaten => _kontodaten;

  /// Verbleibende PIN-Versuche bis zur Selbstsperre (REQ-002 K9).
  int get verbleibendeVersuche => _verbleibend;

  /// Liest den Speicher und bestimmt den Startzustand.
  Future<void> starten() async {
    _lebenszyklus ??= AppLifecycleListener(
      onStateChange: _lebenszyklusAenderung,
    );
    try {
      final token = await speicher.token();
      if (await speicher.selbstsperreAusstehend()) {
        _setze(const SelbstsperreAusstehend());
        await selbstsperreWiederholen();
        return;
      }
      final pin = await speicher.pinHash();
      if (token == null || pin == null) {
        // Unvollständiger Zustand (z. B. Abbruch vor dem Festlegen der PIN).
        if (token != null || pin != null) await _allesLoeschen();
        _setze(const OhneKonto());
        return;
      }
      final fehlversuche = await speicher.pinFehlversuche();
      _verbleibend = maxFehlversuche - fehlversuche;
      if (fehlversuche >= maxFehlversuche) {
        // Die Selbstsperre wurde ausgelöst, aber nicht mehr gestartet.
        await _selbstsperre();
        return;
      }
      _setze(const Gesperrt());
    } on Exception catch (e) {
      await _speicherDefekt(e);
    }
  }

  /// Prüft die PIN; zählt Fehlversuche, löst nach fünf die Selbstsperre aus.
  Future<void> pinPruefen(String pin) async {
    if (_zustand is! Gesperrt || _beschaeftigt) return;
    _beschaeftigt = true;
    try {
      final gespeichert = await speicher.pinHash();
      if (gespeichert == null) {
        throw const FormatException('PIN-Prüfwert fehlt');
      }
      // Der Zähler steht vor der Prüfung im Speicher, damit ein Abbruch der
      // App während der Prüfung keinen Versuch kostenlos macht.
      final n = await speicher.pinFehlversuche() + 1;
      await speicher.pinFehlversucheSetzen(n);
      if (PinHash.pruefen(pin, gespeichert)) {
        await speicher.pinFehlversucheSetzen(0);
        _verbleibend = maxFehlversuche;
        await _entsperren();
      } else if (n >= maxFehlversuche) {
        _verbleibend = 0;
        await _selbstsperre();
      } else {
        _verbleibend = maxFehlversuche - n;
        notifyListeners();
      }
    } on Exception catch (e) {
      await _speicherDefekt(e);
    } finally {
      _beschaeftigt = false;
    }
  }

  /// Wiederholt eine noch nicht bestätigte Selbstsperre (beim Start und vor
  /// jeder Anmeldung); erst 204 oder 401 löschen Token und Merker.
  Future<void> selbstsperreWiederholen() async {
    try {
      final token = await speicher.token();
      if (token == null) {
        await _allesLoeschen();
        _setze(const OhneKonto());
        return;
      }
      switch (await api.selbstSperren(token)) {
        case Erfolg() || NichtGebunden():
          await _allesLoeschen();
          _setze(const OhneKonto());
        case ApiFehler() || KeineVerbindung():
          _setze(const SelbstsperreAusstehend());
      }
    } on Exception catch (e) {
      await _speicherDefekt(e);
    }
  }

  /// Schließt Registrierung oder Anmeldung ab: speichert Token, PIN-Prüfwert
  /// und Kontodaten aus [bindung] und entsperrt (REQ-001 K6, K7, REQ-019 K1).
  /// Ein früherer Merker der Selbstsperre wird dabei gelöscht.
  Future<void> binden(Bindung bindung, String pin) async {
    if (Eingaben.pruefePin(pin) != null) {
      throw ArgumentError('Ungültige PIN');
    }
    try {
      await _allesLoeschen();
      await speicher.tokenSetzen(bindung.geraeteToken);
      await speicher.pinHashSetzen(PinHash.erzeugen(pin));
      await speicher.pinFehlversucheSetzen(0);
      await speicher.kontodatenSetzen(bindung.konto);
      _kontodaten = bindung.konto;
      _hinweis = null;
      _setze(const Entsperrt(offline: false));
    } on Exception catch (e) {
      await _speicherDefekt(e);
    }
  }

  /// Meldet das Gerät ab (REQ-003 K1, K14). Erst nach 204 oder 401 werden
  /// alle Daten gelöscht; ohne Verbindung bleibt alles wie es ist.
  Future<AbmeldeErgebnis> abmelden() async {
    try {
      final token = await speicher.token();
      if (token == null) throw const FormatException('Token fehlt');
      switch (await api.abmelden(token)) {
        case Erfolg() || NichtGebunden():
          await _allesLoeschen();
          _hinweis = null;
          _setze(const OhneKonto());
          return AbmeldeErgebnis.erledigt;
        case KeineVerbindung():
          return AbmeldeErgebnis.keineVerbindung;
        case ApiFehler():
          return AbmeldeErgebnis.fehlgeschlagen;
      }
    } on Exception catch (e) {
      await _speicherDefekt(e);
      return AbmeldeErgebnis.fehlgeschlagen;
    }
  }

  /// Ob die Seiten Biometrie anbieten: Gerät unterstützt sie und die Person
  /// hat sie eingeschaltet (REQ-002 K6, K7).
  Future<bool> biometrieAngeboten() async {
    try {
      return await speicher.biometrieAn() && await biometrie.verfuegbar();
    } on Exception catch (e) {
      await _speicherDefekt(e);
      return false;
    }
  }

  /// Entsperrt mit Biometrie. [BioErgebnis.abgebrochen],
  /// [BioErgebnis.fehlgeschlagen] und [BioErgebnis.nichtVerfuegbar] lassen die
  /// App gesperrt (PIN, K7); [BioErgebnis.merkmaleGeaendert] schaltet
  /// Biometrie aus und setzt den Hinweis (K8).
  Future<BioErgebnis> mitBiometrieEntsperren() async {
    if (_zustand is! Gesperrt || _beschaeftigt) {
      return BioErgebnis.fehlgeschlagen;
    }
    _beschaeftigt = true;
    try {
      final ergebnis = await biometrie.entsperren();
      switch (ergebnis) {
        case BioErgebnis.erfolg:
          await speicher.pinFehlversucheSetzen(0);
          _verbleibend = maxFehlversuche;
          await _entsperren();
        case BioErgebnis.merkmaleGeaendert:
          await biometrie.ausschalten();
          await speicher.biometrieAnSetzen(an: false);
          _hinweis = SitzungsHinweis.biometrieGeaendert;
          notifyListeners();
        case BioErgebnis.abgebrochen ||
            BioErgebnis.fehlgeschlagen ||
            BioErgebnis.nichtVerfuegbar:
          break;
      }
      return ergebnis;
    } on Exception catch (e) {
      await _speicherDefekt(e);
      return BioErgebnis.fehlgeschlagen;
    } finally {
      _beschaeftigt = false;
    }
  }

  /// Schaltet Biometrie ein; verlangt die PIN der Person (REQ-002 K5). Gibt
  /// null zurück, wenn die PIN falsch war.
  Future<BioErgebnis?> biometrieEinschalten(String pin) async {
    try {
      final gespeichert = await speicher.pinHash();
      if (gespeichert == null) throw const FormatException('Prüfwert fehlt');
      // Wie bei `pinPruefen`: Der Zähler steht vor der Prüfung im Speicher und
      // zählt gemeinsam mit dem Entsperren (REQ-002 K10, K11, K15).
      final n = await speicher.pinFehlversuche() + 1;
      await speicher.pinFehlversucheSetzen(n);
      if (!PinHash.pruefen(pin, gespeichert)) {
        if (n >= maxFehlversuche) {
          _verbleibend = 0;
          await _selbstsperre();
        } else {
          _verbleibend = maxFehlversuche - n;
          notifyListeners();
        }
        return null;
      }
      await speicher.pinFehlversucheSetzen(0);
      _verbleibend = maxFehlversuche;
      final ergebnis = await biometrie.einschalten();
      if (ergebnis == BioErgebnis.erfolg) {
        await speicher.biometrieAnSetzen(an: true);
      }
      return ergebnis;
    } on Exception catch (e) {
      await _speicherDefekt(e);
      return null;
    }
  }

  /// Schaltet Biometrie aus.
  Future<void> biometrieAusschalten() async {
    try {
      await biometrie.ausschalten();
      await speicher.biometrieAnSetzen(an: false);
    } on Exception catch (e) {
      await _speicherDefekt(e);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _lebenszyklus?.dispose();
    super.dispose();
  }

  Future<void> _entsperren() async {
    final token = await speicher.token();
    if (token == null) throw const FormatException('Token fehlt');
    switch (await api.konto(token)) {
      case Erfolg(:final wert):
        await speicher.kontodatenSetzen(wert);
        _kontodaten = wert;
        _hinweis = null;
        _setze(const Entsperrt(offline: false));
      case KeineVerbindung():
        // Ohne Netz mit den zuletzt geladenen Daten weiterarbeiten (K12).
        _kontodaten = await speicher.kontodaten();
        _hinweis = SitzungsHinweis.keineVerbindung;
        _setze(const Entsperrt(offline: true));
      case ApiFehler():
        // Das Backend ist erreichbar, aber gestört (K14).
        _kontodaten = await speicher.kontodaten();
        _hinweis = SitzungsHinweis.dienstNichtErreichbar;
        _setze(const Entsperrt(offline: true));
      case NichtGebunden():
        await _allesLoeschen();
        _hinweis = SitzungsHinweis.bitteNeuAnmelden;
        _setze(const OhneKonto());
    }
  }

  /// Selbstsperre nach fünf falschen PINs (REQ-002 K10): zuerst Merker setzen
  /// und alles außer Token und Merker löschen, dann das Backend informieren.
  Future<void> _selbstsperre() async {
    await speicher.selbstsperreAusstehendSetzen(wert: true);
    await _biometrieAusschalten();
    await speicher.loeschenAusserSelbstsperre();
    _kontodaten = null;
    _setze(const SelbstsperreAusstehend());
    await selbstsperreWiederholen();
  }

  /// Löscht alle Daten (auch den geschützten Bereich der Biometrie).
  Future<void> _allesLoeschen() async {
    _kontodaten = null;
    _verbleibend = maxFehlversuche;
    await _biometrieAusschalten();
    await speicher.loeschen();
  }

  /// Entfernt den geschützten Eintrag der Biometrie, aber nur, wenn sie
  /// eingeschaltet war (sonst könnte das Betriebssystem unnötig fragen).
  Future<void> _biometrieAusschalten() async {
    try {
      if (await speicher.biometrieAn()) await biometrie.ausschalten();
    } on Exception catch (e) {
      debugPrint(
        'Biometrie konnte nicht ausgeschaltet werden: ${e.runtimeType}',
      );
    }
  }

  /// Der geschützte Speicher ist defekt oder liefert Unbrauchbares: alle
  /// Daten löschen, ohne Konto weitermachen mit Hinweis (REQ-003 K12).
  Future<void> _speicherDefekt(Object ursache) async {
    debugPrint('Geschützter Speicher defekt: ${ursache.runtimeType}');
    try {
      await _allesLoeschen();
    } on Exception catch (e) {
      debugPrint('Löschen fehlgeschlagen: ${e.runtimeType}');
    }
    _hinweis = SitzungsHinweis.bitteNeuAnmelden;
    _setze(const OhneKonto());
  }

  void _setze(SitzungsZustand neu) {
    _zustand = neu;
    notifyListeners();
  }

  void _lebenszyklusAenderung(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      final seit = _hintergrundSeit;
      _hintergrundSeit = null;
      if (seit != null &&
          _zustand is Entsperrt &&
          jetzt().difference(seit) > hintergrundGrenze) {
        _kontodaten = null;
        _hinweis = null;
        _setze(const Gesperrt());
      }
    } else {
      _hintergrundSeit ??= jetzt();
    }
  }
}
