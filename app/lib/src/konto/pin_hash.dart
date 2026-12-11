import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// PBKDF2-HMAC-SHA256 für den PIN-Prüfwert
/// (`pbkdf2-sha256$<iterationen>$<salz b64>$<hash b64>`).
abstract final class PinHash {
  static const String _kennung = 'pbkdf2-sha256';
  static const int _salzLaenge = 16;
  static const int _hashLaenge = 32;

  /// Startwert nach design.md; der Wert steht im gespeicherten Prüfwert, eine
  /// spätere Senkung nach Messung auf einem Gerät bleibt lesbar.
  static const int iterationen = 100000;

  /// Erzeugt den Prüfwert mit 16 Byte Salz.
  static String erzeugen(String pin) {
    final zufall = Random.secure();
    final salz = Uint8List.fromList([
      for (var i = 0; i < _salzLaenge; i++) zufall.nextInt(256),
    ]);
    final hash = _pbkdf2(utf8.encode(pin), salz, iterationen, _hashLaenge);
    return '$_kennung\$$iterationen\$${base64.encode(salz)}'
        '\$${base64.encode(hash)}';
  }

  /// Prüft [pin] gegen [gespeichert]; wirft `FormatException` bei falschem
  /// Format.
  static bool pruefen(String pin, String gespeichert) {
    final teile = gespeichert.split(r'$');
    if (teile.length != 4 || teile[0] != _kennung) {
      throw const FormatException('PIN-Prüfwert hat ein unbekanntes Format');
    }
    final n = int.tryParse(teile[1]);
    if (n == null || n < 1) {
      throw const FormatException('PIN-Prüfwert: ungültige Iterationszahl');
    }
    final salz = base64.decode(teile[2]);
    final erwartet = base64.decode(teile[3]);
    if (salz.isEmpty || erwartet.isEmpty) {
      throw const FormatException('PIN-Prüfwert: Salz oder Hash leer');
    }
    final berechnet = _pbkdf2(utf8.encode(pin), salz, n, erwartet.length);
    var unterschied = 0;
    for (var i = 0; i < erwartet.length; i++) {
      unterschied |= erwartet[i] ^ berechnet[i];
    }
    return unterschied == 0;
  }

  /// PBKDF2 mit HMAC-SHA256 (RFC 8018), [laenge] Byte.
  static Uint8List _pbkdf2(
    List<int> passwort,
    List<int> salz,
    int n,
    int laenge,
  ) {
    final hmac = Hmac(sha256, passwort);
    final bloecke = (laenge + _hashLaenge - 1) ~/ _hashLaenge;
    final ergebnis = Uint8List(bloecke * _hashLaenge);
    for (var block = 1; block <= bloecke; block++) {
      var u = Uint8List.fromList(
        hmac.convert([
          ...salz,
          (block >> 24) & 0xff,
          (block >> 16) & 0xff,
          (block >> 8) & 0xff,
          block & 0xff,
        ]).bytes,
      );
      final t = Uint8List.fromList(u);
      for (var i = 1; i < n; i++) {
        u = Uint8List.fromList(hmac.convert(u).bytes);
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      ergebnis.setRange((block - 1) * _hashLaenge, block * _hashLaenge, t);
    }
    return Uint8List.sublistView(ergebnis, 0, laenge);
  }
}
