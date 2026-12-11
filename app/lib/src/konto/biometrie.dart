import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Ergebnis einer biometrischen Aktion.
enum BioErgebnis {
  /// Erfolgreich.
  erfolg,

  /// Von der Person abgebrochen.
  abgebrochen,

  /// Fehlgeschlagen.
  fehlgeschlagen,

  /// Biometrische Merkmale wurden geändert (REQ-002 K8).
  merkmaleGeaendert,

  /// Auf diesem Gerät nicht verfügbar.
  nichtVerfuegbar,
}

/// Biometrische Entsperrung (ADR 0005).
abstract class Biometrie {
  /// Ob Biometrie angeboten werden kann.
  Future<bool> verfuegbar();

  /// Schaltet Biometrie ein: erfolg, abgebrochen oder nichtVerfuegbar.
  Future<BioErgebnis> einschalten();

  /// Entsperrt: erfolg, abgebrochen, fehlgeschlagen oder merkmaleGeaendert.
  Future<BioErgebnis> entsperren();

  /// Schaltet Biometrie aus.
  Future<void> ausschalten();
}

/// [Biometrie] mit `local_auth` und biometrisch geschütztem Eintrag.
///
/// Nach ADR 0005: `local_auth` beantwortet nur, ob das Gerät Biometrie
/// anbietet. Der Dialog kommt vom Lesen eines Zufallswerts in einem zweiten,
/// biometrisch geschützten Bereich von `flutter_secure_storage`; das
/// Betriebssystem macht den Schlüssel bei geänderten Merkmalen ungültig.
///
/// Die Zuordnung der Plattformfehler zu [BioErgebnis] stützt sich auf den
/// Quelltext von `flutter_secure_storage` 11.2.0 und ist auf echten Geräten
/// noch nicht bestätigt (Aufgabe T0b in `specs/features/konto/tasks.md`).
class PlattformBiometrie implements Biometrie {
  /// Erstellt die Biometrie; Speicher und Geräteabfrage sind für Tests
  /// austauschbar.
  new({
    FlutterSecureStorage? speicher,
    Future<List<BiometricType>> Function()? verfuegbareArten,
  }) : _speicher = speicher ?? _geschuetzterBereich,
       _verfuegbareArten =
           verfuegbareArten ?? LocalAuthentication().getAvailableBiometrics;

  /// Schlüssel des Zufallswerts im geschützten Bereich.
  static const String schluessel = 'bio_geheimnis';

  // Android: starke Biometrie bei jedem Zugriff, kein stilles Zurücksetzen
  // (ein Zurücksetzen würde K8 verbergen). iOS: Eintrag nur mit den aktuell
  // eingerichteten Merkmalen lesbar; eigener Dienstname, damit `deleteAll`
  // des Hauptspeichers diesen Bereich nicht berührt und umgekehrt.
  static const FlutterSecureStorage _geschuetzterBereich = FlutterSecureStorage(
    aOptions: AndroidOptions.biometric(
      enforceBiometrics: true,
      biometricType: AndroidBiometricType.strongBiometricOnly,
      requireBiometricsPerOperation: true,
      resetOnError: false,
      storageNamespace: 'digiro_bio',
      biometricPromptTitle: 'Digiro entsperren',
      biometricPromptSubtitle: 'Mit Fingerabdruck oder Gesicht',
      biometricPromptNegativeButton: 'PIN verwenden',
    ),
    iOptions: IOSOptions(
      accountName: 'digiro_bio',
      accessibility: KeychainAccessibility.unlocked_this_device,
      accessControlFlags: [AccessControlFlag.biometryCurrentSet],
    ),
  );

  final FlutterSecureStorage _speicher;
  final Future<List<BiometricType>> Function() _verfuegbareArten;

  @override
  Future<bool> verfuegbar() async {
    try {
      final arten = await _verfuegbareArten();
      // Der geschützte Bereich verlangt starke Biometrie; "weak" genügt nicht.
      return arten.any((a) => a != BiometricType.weak);
    } on PlatformException catch (e) {
      debugPrint('Biometrie-Abfrage fehlgeschlagen: ${e.code}');
      return false;
    }
  }

  @override
  Future<BioErgebnis> einschalten() async {
    if (!await verfuegbar()) return BioErgebnis.nichtVerfuegbar;
    final zufall = Random.secure();
    final wert = base64.encode([
      for (var i = 0; i < 32; i++) zufall.nextInt(256),
    ]);
    try {
      await _speicher.write(key: schluessel, value: wert);
      return BioErgebnis.erfolg;
    } on PlatformException catch (e) {
      final ergebnis = ergebnisAusFehler(e);
      // Beim Einschalten ist "Merkmale geändert" nicht möglich; jede andere
      // Ursache außer Abbruch heißt: auf diesem Gerät nicht nutzbar.
      return switch (ergebnis) {
        BioErgebnis.abgebrochen => BioErgebnis.abgebrochen,
        _ => BioErgebnis.nichtVerfuegbar,
      };
    }
  }

  @override
  Future<BioErgebnis> entsperren() async {
    try {
      final wert = await _speicher.read(key: schluessel);
      // Der Eintrag wurde beim Einschalten angelegt. Fehlt er jetzt, hat das
      // Betriebssystem ihn wegen geänderter Merkmale entfernt (iOS).
      return wert == null ? BioErgebnis.merkmaleGeaendert : BioErgebnis.erfolg;
    } on PlatformException catch (e) {
      return ergebnisAusFehler(e);
    }
  }

  @override
  Future<void> ausschalten() => _speicher.deleteAll();

  /// Ordnet einen Fehler des geschützten Speichers einem [BioErgebnis] zu.
  ///
  /// Android meldet `Biometric authentication error [<Code>]: …` (Codes des
  /// `BiometricPrompt`), `BIOMETRIC_UNAVAILABLE: …` und bei geänderten
  /// Merkmalen die Ausnahme `KeyPermanentlyInvalidatedException`. iOS meldet
  /// den `OSStatus` in `details`.
  @visibleForTesting
  static BioErgebnis ergebnisAusFehler(PlatformException e) {
    final text = '${e.message} ${e.details}'.toLowerCase();
    if (text.contains('permanently invalidated') ||
        text.contains('keypermanentlyinvalidated')) {
      return BioErgebnis.merkmaleGeaendert;
    }
    if (text.contains('biometric_unavailable')) {
      return BioErgebnis.nichtVerfuegbar;
    }
    final androidCode = RegExp(r'biometric authentication error \[(\d+)\]')
        .firstMatch(text)
        ?.group(1);
    if (androidCode != null) {
      // 5 ERROR_CANCELED, 10 ERROR_USER_CANCELED, 13 ERROR_NEGATIVE_BUTTON
      return const {'5', '10', '13'}.contains(androidCode)
          ? BioErgebnis.abgebrochen
          : BioErgebnis.fehlgeschlagen;
    }
    return switch (e.details) {
      -128 => BioErgebnis.abgebrochen, // errSecUserCanceled
      -25300 => BioErgebnis.merkmaleGeaendert, // errSecItemNotFound
      _ => BioErgebnis.fehlgeschlagen,
    };
  }
}
