import 'package:digiro/src/konto/eingaben.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('REQ-001 K3, K10, K28: Namen', () {
    test(
      'REQ-001 K3: Umlaute, Akzente, Bindestriche, Apostrophe, Leerzeichen',
      () {
        for (final n in [
          'Müller-Lüdenscheidt',
          "O'Brien",
          'D’Artagnan',
          'Jean Luc',
          'José',
          'Łukasz',
          'Nguyễn',
        ]) {
          expect(Eingaben.pruefeName(n), isNull, reason: n);
        }
      },
    );

    test('REQ-001 K10: leer oder nur Leerraum ist leer', () {
      for (final n in ['', ' ', '   ', '\t', ' \n ']) {
        expect(Eingaben.pruefeName(n), 'leer', reason: '"$n"');
      }
    });

    test('REQ-001 K28: Grenzwerte 100 und 101 Codepoints', () {
      expect(Eingaben.pruefeName('a' * 100), isNull);
      expect(Eingaben.pruefeName('a' * 101), 'zu_lang');
    });

    test('REQ-001 K28: Zeichen außerhalb der BMP zählen als ein Zeichen', () {
      // U+20000 ist ein Buchstabe, hat aber zwei UTF-16-Einheiten.
      final zeichen = String.fromCharCode(0x20000);
      expect(zeichen.length, 2);
      expect(Eingaben.pruefeName(zeichen * 100), isNull);
      expect(Eingaben.pruefeName(zeichen * 101), 'zu_lang');
    });

    test('REQ-001 K28: ein zerlegtes é (e + Akzent) zählt als 2', () {
      expect(Eingaben.pruefeName('é' * 50), isNull);
      expect(Eingaben.pruefeName('é' * 51), 'zu_lang');
      expect(Eingaben.pruefeName('é' * 100), isNull);
      expect(Eingaben.pruefeName('é' * 101), 'zu_lang');
    });

    test('REQ-001 K28: Leerraum außen zählt nicht mit', () {
      expect(Eingaben.pruefeName('  ${'a' * 100}\t '), isNull);
      expect(Eingaben.pruefeName('${'a' * 50} ${'a' * 50}'), 'zu_lang');
    });

    test('REQ-001 K28: Ziffern und Sonderzeichen sind ungültig', () {
      for (final n in [
        'Anna2',
        'R2-D2',
        'a@b',
        'Max_Mustermann',
        'Max\nMustermann',
        'Max😀',
        '<b>Max</b>',
        'Max.',
      ]) {
        expect(Eingaben.pruefeName(n), 'ungueltig', reason: n);
      }
    });
  });

  group('REQ-001 K8: E-Mail', () {
    test('REQ-001 K8: gültige Adressen', () {
      for (final e in [
        'anna@example.org',
        'a.b-c_d+tag@sub.example.co.uk',
        'A@B.DE',
      ]) {
        expect(Eingaben.pruefeEmail(e), isNull, reason: e);
      }
    });

    test('REQ-001 K8: ungültige Adressen', () {
      for (final e in [
        '',
        'anna.example.org',
        'a@b@example.org',
        '@example.org',
        'anna@example',
        'an na@example.org',
        'anna@exa mple.org',
        'a\r\nb@example.org',
        '${'a' * 250}@example.org',
      ]) {
        expect(Eingaben.pruefeEmail(e), 'ungueltig', reason: e);
      }
    });

    test('REQ-001 K8: genau 254 Zeichen erlaubt, 255 nicht', () {
      const rest = '@example.org';
      expect(Eingaben.pruefeEmail('a' * (254 - rest.length) + rest), isNull);
      expect(
        Eingaben.pruefeEmail('a' * (255 - rest.length) + rest),
        'ungueltig',
      );
    });
  });

  group('REQ-001 K8, K9: Mobilnummer (nur deutsche Mobilfunknummern)', () {
    test('REQ-001 K9: +49 15x/16x/17x mit 8 oder 9 weiteren Ziffern', () {
      expect(Eingaben.pruefeMobilnummer('+4915112345678'), isNull);
      expect(Eingaben.pruefeMobilnummer('+491511234567'), isNull);
      expect(Eingaben.pruefeMobilnummer('+4916012345678'), isNull);
      expect(Eingaben.pruefeMobilnummer('+4917612345678'), isNull);
    });

    test(
      'REQ-001 K9: andere formal gültige Nummern sind nicht unterstützt',
      () {
        for (final n in [
          '+4367712345678',
          '+33612345678',
          '+4930123456',
          '+4918012345678',
          '+491412345678',
          '+491511234567',
          '+4915112345678901',
        ]) {
          expect(
            Eingaben.pruefeMobilnummer(n),
            'nicht_unterstuetzt',
            reason: n,
          );
        }
      },
    );

    test('REQ-001 K8: formal ungültige Nummern', () {
      for (final n in [
        '',
        '015112345678',
        '004915112345678',
        '+0151123456789',
        '+49 151 12345678',
        '+49151abc45678',
        '+4915112',
        '+4915112345678901',
        '4915112345678',
        '+4915112345678\n',
      ]) {
        expect(Eingaben.pruefeMobilnummer(n), 'ungueltig', reason: n);
      }
    });
  });

  group('REQ-001 K19-21: App-PIN', () {
    test('REQ-001 K19: genau 6 Ziffern', () {
      for (final p in [
        '',
        '1',
        '13579',
        '1357900',
        'abcdef',
        '13579a',
        '١٣٥٧٩٠',
      ]) {
        expect(Eingaben.pruefePin(p), isNotNull, reason: p);
      }
      expect(Eingaben.pruefePin('135790'), isNull);
    });

    test('REQ-001 K20: sechs gleiche Ziffern', () {
      for (var d = 0; d <= 9; d++) {
        expect(Eingaben.pruefePin('$d' * 6), isNotNull, reason: '$d' * 6);
      }
    });

    test('REQ-001 K21: lückenlose auf- und absteigende Folgen', () {
      for (final p in [
        '012345',
        '123456',
        '234567',
        '345678',
        '456789',
        '987654',
        '876543',
        '765432',
        '654321',
        '543210',
      ]) {
        expect(Eingaben.pruefePin(p), isNotNull, reason: p);
      }
      // fast eine Folge, aber nicht lückenlos
      expect(Eingaben.pruefePin('123457'), isNull);
      expect(Eingaben.pruefePin('135792'), isNull);
    });

    test(
      'REQ-001 K19-21: die Meldung nennt die jeweilige Regel (verschieden)',
      () {
        final laenge = Eingaben.pruefePin('1234');
        final gleich = Eingaben.pruefePin('111111');
        final folge = Eingaben.pruefePin('123456');
        for (final m in [laenge, gleich, folge]) {
          expect(m, isNotNull);
          expect(m, isNotEmpty);
        }
        expect({laenge, gleich, folge}, hasLength(3));
      },
    );
  });
}
