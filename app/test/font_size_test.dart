import 'package:flutter_test/flutter_test.dart';
import 'package:parqueadero_app/core/theme.dart';

void main() {
  test('tamaño de letra: pequeña, mediana, grande y muy grande', () {
    expect(FontSizeController.labels, ['Pequeña', 'Mediana', 'Grande', 'Muy grande']);
    expect(FontSizeController.factorFor(0), 0.9);
    expect(FontSizeController.factorFor(1), 1.0);
    expect(FontSizeController.factorFor(2), 1.2);
    expect(FontSizeController.factorFor(3), 1.4);
    // Un valor fuera de rango no rompe la app
    expect(FontSizeController.factorFor(9), 1.4);
    expect(FontSizeController().value, FontSizeController.normal);
  });
}
