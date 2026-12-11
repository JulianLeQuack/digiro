import 'package:digiro/src/konto/eingaben.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiri_check/kiri_check.dart';

const _folgen = {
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
};

bool _pinGueltig(String pin) =>
    RegExp(r'^[0-9]{6}$').hasMatch(pin) &&
    pin.split('').toSet().length > 1 &&
    !_folgen.contains(pin);

const _buchstaben = ['a', 'Z', 'ä', 'Ö', 'ß', 'é', 'ñ', '世', '𠀀'];
const _andereErlaubte = ['́', '-', "'", '’', ' '];
const _verboten = ['1', '7', '@', '_', '😀', '\n', '\t', '<', '.', '€'];

int _codepoints(String s) => s.runes.length;

void main() {
  property('REQ-001 K19-21: Eigenschaft 1: PIN-Regel für Ziffernfolgen', () {
    forAll(list(integer(min: 0, max: 9), minLength: 5, maxLength: 7), (
      ziffern,
    ) {
      final pin = ziffern.join();
      expect(Eingaben.pruefePin(pin) == null, _pinGueltig(pin), reason: pin);
    }, maxExamples: 500);
  });

  property('REQ-001 K19: Eigenschaft 1: beliebige Zeichenketten', () {
    forAll(string(maxLength: 10), (s) {
      expect(Eingaben.pruefePin(s) == null, _pinGueltig(s), reason: s);
    });
  });

  test('REQ-001 K19-21: Eigenschaft 1: genau 999 980 von 10^6 PINs gültig', () {
    var gueltig = 0;
    for (var i = 0; i < 1000000; i++) {
      final pin = i.toString().padLeft(6, '0');
      final erwartet = _pinGueltig(pin);
      final ist = Eingaben.pruefePin(pin) == null;
      if (ist != erwartet) fail('PIN $pin: erwartet $erwartet, war $ist');
      if (ist) gueltig++;
    }
    expect(gueltig, 999980);
  });

  property(
    'REQ-001 K3, K28: Eigenschaft 2: erlaubte Namen werden angenommen',
    () {
      forAll(
        list(
          constantFrom([..._buchstaben, ..._andereErlaubte]),
          minLength: 0,
          maxLength: 98,
        ),
        (mitte) {
          final name = 'a${mitte.join()}b';
          expect(_codepoints(name), inInclusiveRange(2, 100));
          expect(Eingaben.pruefeName(name), isNull, reason: name);
        },
        maxExamples: 300,
      );
    },
  );

  property('REQ-001 K10: Eigenschaft 3: Leerraum allein ist leer', () {
    forAll(list(constantFrom([' ', '\t', '\n', ' ', ' ']), maxLength: 20), (
      teile,
    ) {
      expect(Eingaben.pruefeName(teile.join()), 'leer');
    });
  });

  property(
    'REQ-001 K28: Eigenschaft 3: mehr als 100 Codepoints sind zu lang',
    () {
      forAll(list(constantFrom(_buchstaben), minLength: 101, maxLength: 140), (
        teile,
      ) {
        final name = teile.join();
        expect(_codepoints(name), greaterThan(100));
        expect(Eingaben.pruefeName(name), 'zu_lang');
      }, maxExamples: 200);
    },
  );

  property(
    'REQ-001 K28: Eigenschaft 3: nicht erlaubter Codepoint ist ungültig',
    () {
      forAll(
        combine3(
          list(
            constantFrom([..._buchstaben, ..._andereErlaubte]),
            maxLength: 20,
          ),
          constantFrom(_verboten),
          list(
            constantFrom([..._buchstaben, ..._andereErlaubte]),
            maxLength: 20,
          ),
        ),
        (t) {
          final name = 'a${t.$1.join()}${t.$2}${t.$3.join()}b';
          expect(Eingaben.pruefeName(name), 'ungueltig', reason: name);
        },
        maxExamples: 300,
      );
    },
  );

  property(
    'REQ-001 K9: Eigenschaft 5: deutsche Mobilfunknummern werden angenommen',
    () {
      forAll(
        combine2(
          constantFrom(['5', '6', '7']),
          list(integer(min: 0, max: 9), minLength: 8, maxLength: 9),
        ),
        (t) {
          expect(
            Eingaben.pruefeMobilnummer('+491${t.$1}${t.$2.join()}'),
            isNull,
          );
        },
        maxExamples: 300,
      );
    },
  );

  property(
    'REQ-001 K9: Eigenschaft 5: andere Nummern sind nicht_unterstuetzt',
    () {
      final mobil = RegExp(r'^\+491[5-7][0-9]{8,9}$');
      forAll(
        combine2(
          integer(min: 1, max: 9),
          list(integer(min: 0, max: 9), minLength: 7, maxLength: 14),
        ),
        (t) {
          final nummer = '+${t.$1}${t.$2.join()}';
          if (mobil.hasMatch(nummer)) return;
          expect(Eingaben.pruefeMobilnummer(nummer), 'nicht_unterstuetzt');
        },
        maxExamples: 300,
      );
    },
  );
}
