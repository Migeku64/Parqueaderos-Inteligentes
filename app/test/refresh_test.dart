import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parqueadero_app/widgets/common.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('F5 recarga los datos de la pantalla y otras teclas no', () {
    final antes = refreshAll.value;
    KeyDownEvent tecla(LogicalKeyboardKey l, PhysicalKeyboardKey p) =>
        KeyDownEvent(physicalKey: p, logicalKey: l, timeStamp: Duration.zero);
    expect(refreshKeyHandler(tecla(LogicalKeyboardKey.f5, PhysicalKeyboardKey.f5)), isTrue);
    expect(refreshAll.value, antes + 1);
    expect(refreshKeyHandler(tecla(LogicalKeyboardKey.keyA, PhysicalKeyboardKey.keyA)), isFalse);
    expect(refreshAll.value, antes + 1);
  });
}
