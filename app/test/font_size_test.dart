import 'package:flutter_test/flutter_test.dart';
import 'package:parqueadero_app/core/theme.dart';

void main() {
  test('letra grande: agranda 25 % y vuelve al tamaño normal', () {
    expect(FontSizeController.factorFor(true), 1.25);
    expect(FontSizeController.factorFor(false), 1.0);
    final c = FontSizeController();
    expect(c.isBig, isFalse);
  });
}
