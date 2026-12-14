import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const FlutterSecureStorage demoPlattformSpeicher = FlutterSecureStorage();

abstract class DemoKontoApi implements KontoApi {
  factory DemoKontoApi({required Geraetespeicher speicher}) => throw UnimplementedError();
  static const String code = '123456';
  static const String geraeteToken = 'demo-geraet';
  static const int maxFehlversuche = 5;
}
