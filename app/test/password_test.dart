import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parqueadero_app/widgets/password.dart';

void main() {
  test('seguridad de la contraseña: débil, media y segura', () {
    expect(passwordStrength(''), 0);
    expect(strengthLabel(passwordStrength('abc')), 'Débil');
    expect(strengthLabel(passwordStrength('nueva1234')), 'Media');
    expect(strengthLabel(passwordStrength('Nueva#2026')), 'Segura');
    expect(isStrongPassword('Nueva2026'), isFalse); // falta el carácter especial
    expect(isStrongPassword('Ñandú#2026'), isTrue); // letras con tilde y eñe
    final faltan = passwordRules('nueva1234').where((r) => !r.ok).map((r) => r.label).toList();
    expect(faltan.length, 2);
    expect(faltan.first, 'Una mayúscula');
  });

  testWidgets('el medidor muestra el nivel y los requisitos', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: PasswordStrengthMeter(password: 'Nueva#2026'))));
    expect(find.text('Seguridad: Segura'), findsOneWidget);
    expect(find.text('Una mayúscula'), findsOneWidget);
  });
}
