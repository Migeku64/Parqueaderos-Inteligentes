import 'package:flutter_test/flutter_test.dart';
import 'package:parqueadero_app/widgets/privacy.dart';

void main() {
  test('el aviso de privacidad explica datos, finalidad, derechos y cómo ejercerlos', () {
    final titles = privacySections.map((s) => s.$1).toList();
    expect(titles, containsAll(['Responsable', 'Datos que se guardan', 'Para qué se usan', 'Sus derechos', 'Cómo ejercerlos']));
    final all = privacySections.map((s) => s.$2).join(' ');
    expect(all, contains('Superintendencia de Industria y Comercio'));
    expect(all, contains('cifrada'));
  });
}
