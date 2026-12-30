import 'package:flutter_test/flutter_test.dart';
import 'package:parqueadero_app/core/format.dart';

void main() {
  test('formatea dinero en pesos', () {
    expect(fmtMoney(150000), '\$150.000');
    expect(fmtMoney('85000.00'), '\$85.000');
    expect(fmtMoney(0), '\$0');
  });

  test('normaliza placas', () {
    expect(normalizePlate('abc-123'), 'ABC123');
    expect(normalizePlate(' klm 12f '), 'KLM12F');
  });

  test('fechas en español', () {
    expect(fmtDate('2026-04-29'), '29/04/2026');
    expect(fmtLongDate('2026-04-29'), 'miércoles, 29 de abril de 2026');
    expect(isoDate(DateTime(2026, 1, 5)), '2026-01-05');
    // Cuenta regresiva hasta el sorteo
    final hoy = DateTime(2026, 11, 26, 15, 30);
    expect(countdown('2026-11-26', hoy), 'Es hoy');
    expect(countdown('2026-11-27', hoy), 'Falta 1 día');
    expect(countdown('2026-12-01', hoy), 'Faltan 5 días');
    expect(countdown('2026-11-20', hoy), isNull);
    // Lo que le queda a la celda asignada
    expect(daysLeft('2026-11-26', hoy), 'Vence hoy');
    expect(daysLeft('2026-11-27', hoy), 'Le queda 1 día');
    expect(daysLeft('2027-04-13', DateTime(2026, 12, 28, 16)), 'Le quedan 106 días');
    expect(daysLeft('2026-11-20', hoy), isNull);
    expect(daysUntil('2026-12-03', hoy), 7);
    // Reloj de Control de acceso
    expect(fmtClock(DateTime(2026, 12, 29, 20, 5, 32)), '8:05:32 p. m.');
    expect(fmtClock(DateTime(2026, 12, 29, 0, 7, 9)), '12:07:09 a. m.');
    expect(fmtClock(DateTime(2026, 12, 29, 12, 0, 0)), '12:00:00 p. m.');
    expect(fmtClockOf(null), '—');
    expect(fmtClock(DateTime(2026, 12, 29, 20, 5, 32), h24: true), '20:05:32');
    expect(fmtClock(DateTime(2026, 12, 29, 7, 4, 3), h24: true), '07:04:03');
  });

  test('hora del sorteo', () {
    expect(fmtHour('08:00:00'), '8:00 a. m.');
    expect(fmtHour('14:30'), '2:30 p. m.');
    expect(fmtHour('00:05'), '12:05 a. m.');
    expect(fmtHour('12:00'), '12:00 p. m.');
    expect(fmtHour(null), '8:00 a. m.');
    expect(parseHour('19:45:00'), (19, 45));
  });

  test('último ingreso de un usuario', () {
    final ahora = DateTime(2026, 11, 29, 22, 15);
    expect(lastLogin(null, ahora), 'Nunca ha ingresado');
    expect(lastLogin(DateTime(2026, 11, 29, 22, 14, 40).toIso8601String(), ahora), 'Último ingreso: hace un momento');
    expect(lastLogin(DateTime(2026, 11, 29, 22, 0).toIso8601String(), ahora), 'Último ingreso: hace 15 min');
    expect(lastLogin(DateTime(2026, 11, 29, 19, 10).toIso8601String(), ahora), 'Último ingreso: hace 3 h');
    expect(lastLogin(DateTime(2026, 11, 28, 19, 30).toIso8601String(), ahora), 'Último ingreso: ayer a las 19:30');
    expect(lastLogin(DateTime(2026, 11, 25, 7, 5).toIso8601String(), ahora), 'Último ingreso: 25/11/2026 a las 07:05');
    expect(previousLogin(null, ahora), 'Este es su primer ingreso');
    expect(lastLogin(null, ahora), 'Nunca ha ingresado');
    expect(previousLogin(DateTime(2026, 11, 28, 19, 30).toIso8601String(), ahora), 'Ingreso anterior: ayer a las 19:30');
  });

  test('valores vacíos y nombres de rol', () {
    expect(fmtDate(null), '—');
    expect(fmtDateTime(''), '—');
    expect(roleLabel('guarda'), 'Guarda de seguridad');
    expect(roleLabel('residente'), 'Residente');
    expect(fmtMoney(-2500), '-\$2.500');
  });

  test('lectura segura de JSON', () {
    expect(asInt('14.000'), 14);
    expect(asDouble('14.500'), 14.5);
    expect(asBool(true), isTrue);
    expect(asList(null), isEmpty);
  });
}
