import 'package:flutter_test/flutter_test.dart';
import 'package:parqueadero_app/core/theme.dart';
import 'package:parqueadero_app/screens/admin/checklist_screen.dart';

void main() {
  test('lista de revisión: título, frase y colores según lo que falte', () {
    expect(checklistTitle(2, 0), 'Faltan cosas por hacer');
    expect(checklistTitle(0, 1), 'Hay cosas por revisar');
    expect(checklistTitle(0, 0), 'Todo listo');
    expect(checklistSubtitle(2, 1), contains('los 2 puntos en rojo'));
    expect(checklistSubtitle(1, 0), contains('el punto en rojo'));
    expect(checklistSubtitle(0, 3), 'Revise los 3 puntos en amarillo.');
    expect(checklistColor('ok'), AppColors.green);
    expect(checklistColor('revisar'), AppColors.amber);
    expect(checklistColor('falta'), AppColors.red);
    expect(serverSeconds(320), '0,3 s');
  });
}
