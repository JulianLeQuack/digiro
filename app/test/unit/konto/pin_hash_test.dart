import 'dart:convert';

import 'package:digiro/src/konto/pin_hash.dart';
import 'package:flutter_test/flutter_test.dart';

/// Baut einen gespeicherten Prüfwert aus Teilen.
String wert(int iterationen, List<int> salz, String hashHex) {
  final hash = <int>[
    for (var i = 0; i < hashHex.length; i += 2)
      int.parse(hashHex.substring(i, i + 2), radix: 16),
  ];
  return 'pbkdf2-sha256\$$iterationen\$${base64.encode(salz)}'
      '\$${base64.encode(hash)}';
}

void main() {
  group(
    'REQ-002 K9: PBKDF2-HMAC-SHA256 gegen veröffentlichte Testvektoren',
    () {
      test(
        'REQ-002 K9: "password"/"salt", 1 Iteration (RFC 6070 für SHA-256)',
        () {
          final gespeichert = wert(
            1,
            utf8.encode('salt'),
            '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
          );
          expect(PinHash.pruefen('password', gespeichert), isTrue);
          expect(PinHash.pruefen('passwore', gespeichert), isFalse);
        },
      );

      test('REQ-002 K9: "password"/"salt", 4096 Iterationen', () {
        final gespeichert = wert(
          4096,
          utf8.encode('salt'),
          'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a',
        );
        expect(PinHash.pruefen('password', gespeichert), isTrue);
        expect(PinHash.pruefen('Password', gespeichert), isFalse);
      });

      test(
        'REQ-002 K9: "passwd"/"salt", 1 Iteration (RFC 7914, erste 32 Byte)',
        () {
          final gespeichert = wert(
            1,
            utf8.encode('salt'),
            '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc',
          );
          expect(PinHash.pruefen('passwd', gespeichert), isTrue);
        },
      );
    },
  );

  group('REQ-002 K9: Erzeugen und Prüfen', () {
    test('REQ-002 K9: erzeugter Prüfwert hat das gespeicherte Format', () {
      final w = PinHash.erzeugen('135790');
      final teile = w.split(r'$');
      expect(teile, hasLength(4));
      expect(teile[0], 'pbkdf2-sha256');
      expect(int.parse(teile[1]), greaterThan(0));
      expect(base64.decode(teile[2]), hasLength(16));
      expect(base64.decode(teile[3]), hasLength(32));
      expect(w, isNot(contains('135790')));
    });

    test('REQ-002 K9: richtige PIN passt, falsche nicht', () {
      final w = PinHash.erzeugen('135790');
      expect(PinHash.pruefen('135790', w), isTrue);
      expect(PinHash.pruefen('135791', w), isFalse);
      expect(PinHash.pruefen('', w), isFalse);
    });

    test('REQ-002 K9: zweimal erzeugt ergibt verschiedene Salze', () {
      expect(PinHash.erzeugen('135790'), isNot(PinHash.erzeugen('135790')));
    });

    test('REQ-002 K9: Iterationen stehen im Wert (2 Iterationen)', () {
      final gespeichert = wert(
        2,
        utf8.encode('salt'),
        'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43',
      );
      expect(PinHash.pruefen('password', gespeichert), isTrue);
    });
  });

  group('REQ-002 K9: falsches Format', () {
    for (final kaputt in [
      '',
      'kaputt',
      r'pbkdf2-sha256$100000$salz',
      r'md5$1$AAAA$AAAA',
      r'pbkdf2-sha256$abc$AAAA$AAAA',
      r'pbkdf2-sha256$0$AAAA$AAAA',
      r'pbkdf2-sha256$1$!!!$AAAA',
      r'pbkdf2-sha256$1$AAAA$AAAA$extra',
    ]) {
      test('REQ-002 K9: "$kaputt" wirft FormatException', () {
        expect(() => PinHash.pruefen('135790', kaputt), throwsFormatException);
      });
    }
  });
}
