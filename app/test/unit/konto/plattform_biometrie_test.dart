// Tests von PlattformBiometrie mit der Attrappe des geschützten Speichers.
// Das Verhalten der echten Plattform (Dialog, Schlüssel-Invalidierung) ist
// unter Linux nicht prüfbar und bleibt Aufgabe T0b (manuell, Gerät).
import 'package:digiro/src/konto/biometrie.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';

PlattformBiometrie _bio(List<BiometricType> arten) => PlattformBiometrie(
  speicher: const FlutterSecureStorage(),
  verfuegbareArten: () async => arten,
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('REQ-002 K6, K7: Verfügbarkeit', () {
    test('REQ-002 K6: starke Biometrie, Fingerabdruck oder Gesicht', () async {
      for (final art in [
        BiometricType.strong,
        BiometricType.fingerprint,
        BiometricType.face,
        BiometricType.iris,
      ]) {
        expect(await _bio([art]).verfuegbar(), isTrue, reason: '$art');
      }
    });

    test(
      'REQ-002 K7: keine oder nur schwache Biometrie: nicht verfügbar',
      () async {
        expect(await _bio([]).verfuegbar(), isFalse);
        expect(await _bio([BiometricType.weak]).verfuegbar(), isFalse);
      },
    );

    test('REQ-002 K7: Fehler der Abfrage heißt nicht verfügbar', () async {
      final bio = PlattformBiometrie(
        speicher: const FlutterSecureStorage(),
        verfuegbareArten: () => throw PlatformException(code: 'kaputt'),
      );
      expect(await bio.verfuegbar(), isFalse);
    });
  });

  group('REQ-002 K5, K6, K8: Ablauf mit Attrappe', () {
    test('REQ-002 K5: einschalten legt einen Zufallswert an', () async {
      final bio = _bio([BiometricType.strong]);
      expect(await bio.einschalten(), BioErgebnis.erfolg);
      final roh = await const FlutterSecureStorage().readAll();
      expect(roh[PlattformBiometrie.schluessel], isNotEmpty);
    });

    test('REQ-002 K7: einschalten ohne Biometrie: nicht verfügbar, '
        'nichts gespeichert', () async {
      expect(await _bio([]).einschalten(), BioErgebnis.nichtVerfuegbar);
      expect(await const FlutterSecureStorage().readAll(), isEmpty);
    });

    test('REQ-002 K6: entsperren liest den Eintrag', () async {
      final bio = _bio([BiometricType.strong]);
      await bio.einschalten();
      expect(await bio.entsperren(), BioErgebnis.erfolg);
    });

    test(
      'REQ-002 K8: fehlt der Eintrag, haben sich die Merkmale geändert',
      () async {
        expect(
          await _bio([BiometricType.strong]).entsperren(),
          BioErgebnis.merkmaleGeaendert,
        );
      },
    );

    test('REQ-002 K5: ausschalten entfernt den Eintrag', () async {
      final bio = _bio([BiometricType.strong]);
      await bio.einschalten();
      await bio.ausschalten();
      expect(await const FlutterSecureStorage().readAll(), isEmpty);
    });
  });

  group('REQ-002 K7, K8: Zuordnung der Plattformfehler', () {
    PlatformException android(String text) => PlatformException(
      code: 'Exception encountered',
      message: text,
      details: 'java.lang.Exception: $text\n\tat …',
    );

    test('REQ-002 K7: Abbruch (Android 5, 10, 13; iOS -128)', () {
      for (final c in [5, 10, 13]) {
        expect(
          PlattformBiometrie.ergebnisAusFehler(
            android('Biometric authentication error [$c]: Abgebrochen'),
          ),
          BioErgebnis.abgebrochen,
          reason: '$c',
        );
      }
      expect(
        PlattformBiometrie.ergebnisAusFehler(
          PlatformException(
            code: 'Unexpected security result code',
            details: -128,
          ),
        ),
        BioErgebnis.abgebrochen,
      );
    });

    test('REQ-002 K7: andere Fehler des Dialogs sind Fehlschläge', () {
      for (final c in [1, 3, 7, 9, 11, 14]) {
        expect(
          PlattformBiometrie.ergebnisAusFehler(
            android('Biometric authentication error [$c]: Fehler'),
          ),
          BioErgebnis.fehlgeschlagen,
          reason: '$c',
        );
      }
      expect(
        PlattformBiometrie.ergebnisAusFehler(
          PlatformException(
            code: 'Unexpected security result code',
            details: -25293,
          ),
        ),
        BioErgebnis.fehlgeschlagen,
      );
      expect(
        PlattformBiometrie.ergebnisAusFehler(PlatformException(code: 'x')),
        BioErgebnis.fehlgeschlagen,
      );
    });

    test('REQ-002 K8: ungültig gewordener Schlüssel: Merkmale geändert', () {
      expect(
        PlattformBiometrie.ergebnisAusFehler(
          android('Key permanently invalidated'),
        ),
        BioErgebnis.merkmaleGeaendert,
      );
      expect(
        PlattformBiometrie.ergebnisAusFehler(
          PlatformException(
            code: 'Exception encountered',
            message: 'x',
            details:
                'android.security.keystore.KeyPermanentlyInvalidatedException',
          ),
        ),
        BioErgebnis.merkmaleGeaendert,
      );
      expect(
        PlattformBiometrie.ergebnisAusFehler(
          PlatformException(
            code: 'Unexpected security result code',
            details: -25300,
          ),
        ),
        BioErgebnis.merkmaleGeaendert,
      );
    });

    test('REQ-002 K7: Gerät kann es nicht: nicht verfügbar', () {
      expect(
        PlattformBiometrie.ergebnisAusFehler(
          android('BIOMETRIC_UNAVAILABLE: No fingerprint or face enrolled'),
        ),
        BioErgebnis.nichtVerfuegbar,
      );
    });
  });
}
