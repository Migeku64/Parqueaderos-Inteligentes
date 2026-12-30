// Utilidades para leer JSON de forma segura y formatear fechas/valores.

int asInt(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? double.tryParse(v)?.toInt() ?? fallback;
  return fallback;
}

double asDouble(dynamic v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
}

String asStr(dynamic v, [String fallback = '']) {
  if (v == null) return fallback;
  return v.toString();
}

bool asBool(dynamic v) => v == true || v == 'true' || v == 1;

Map<String, dynamic> asMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> asList(dynamic v) =>
    v is List ? v.map((e) => asMap(e)).toList() : <Map<String, dynamic>>[];

const _months = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'
];
const _weekdays = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

DateTime? parseDate(dynamic v) {
  if (v == null) return null;
  final s = v.toString();
  if (s.isEmpty) return null;
  // Fechas "AAAA-MM-DD" se interpretan como fecha local (sin hora)
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) {
    final p = s.split('-').map(int.parse).toList();
    return DateTime(p[0], p[1], p[2]);
  }
  return DateTime.tryParse(s)?.toLocal();
}

/// Cuenta regresiva hasta una fecha: «Es hoy», «Falta 1 día», «Faltan 5 días».
/// Devuelve null si la fecha ya pasó o no es válida.
String? countdown(dynamic v, [DateTime? now]) {
  final d = parseDate(v);
  if (d == null) return null;
  final n = now ?? DateTime.now();
  final hours = DateTime(d.year, d.month, d.day).difference(DateTime(n.year, n.month, n.day)).inHours;
  final days = (hours / 24).round();
  if (days < 0) return null;
  if (days == 0) return 'Es hoy';
  if (days == 1) return 'Falta 1 día';
  return 'Faltan $days días';
}

/// Días que faltan para una fecha (0 si es hoy); null si ya pasó o no es válida.
int? daysUntil(dynamic v, [DateTime? now]) {
  final d = parseDate(v);
  if (d == null) return null;
  final n = now ?? DateTime.now();
  final hours = DateTime(d.year, d.month, d.day).difference(DateTime(n.year, n.month, n.day)).inHours;
  final days = (hours / 24).round();
  return days < 0 ? null : days;
}

/// Tiempo que le queda a una asignación: «Vence hoy», «Le queda 1 día», «Le quedan 106 días».
String? daysLeft(dynamic v, [DateTime? now]) {
  final days = daysUntil(v, now);
  if (days == null) return null;
  if (days == 0) return 'Vence hoy';
  if (days == 1) return 'Le queda 1 día';
  return 'Le quedan $days días';
}

String two(int n) => n.toString().padLeft(2, '0');

/// Hora del sorteo: '08:00' o '14:30:00' -> '8:00 a. m.' / '2:30 p. m.'; null o vacío -> '8:00 a. m.'
String fmtHour(dynamic v) {
  final s = asStr(v, '08:00');
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(s);
  if (m == null) return '8:00 a. m.';
  final h = int.parse(m.group(1)!);
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${m.group(2)} ${h < 12 ? 'a. m.' : 'p. m.'}';
}

/// '14:30' -> TimeOfDay-like (hora, minuto); por defecto 8:00
(int, int) parseHour(dynamic v) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(asStr(v, '08:00'));
  return m == null ? (8, 0) : (int.parse(m.group(1)!), int.parse(m.group(2)!));
}

/// Ingreso anterior del usuario que tiene la sesión abierta, para el menú de su perfil:
/// «Ingreso anterior: hace 3 h» o «Este es su primer ingreso».
String previousLogin(dynamic v, [DateTime? now]) {
  if (parseDate(v) == null) return 'Este es su primer ingreso';
  return lastLogin(v, now).replaceFirst('Último ingreso', 'Ingreso anterior');
}

/// Último ingreso de un usuario: «Nunca ha ingresado», «hace un momento», «hace 5 min»,
/// «hace 3 h», «ayer a las 19:30» o «25/11/2026 a las 19:30».
String lastLogin(dynamic v, [DateTime? now]) {
  final d = parseDate(v);
  if (d == null) return 'Nunca ha ingresado';
  final n = now ?? DateTime.now();
  final diff = n.difference(d);
  final String when;
  if (diff.inMinutes < 1) {
    when = 'hace un momento';
  } else if (diff.inMinutes < 60) {
    when = 'hace ${diff.inMinutes} min';
  } else if (diff.inHours < 24 && d.day == n.day) {
    when = 'hace ${diff.inHours} h';
  } else {
    final days = DateTime(n.year, n.month, n.day).difference(DateTime(d.year, d.month, d.day)).inDays;
    when = days == 1
        ? 'ayer a las ${two(d.hour)}:${two(d.minute)}'
        : '${two(d.day)}/${two(d.month)}/${d.year} a las ${two(d.hour)}:${two(d.minute)}';
  }
  return 'Último ingreso: $when';
}

/// 2026-04-29 -> "29/04/2026"
String fmtDate(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '—';
  return '${two(d.day)}/${two(d.month)}/${d.year}';
}

/// -> "miércoles, 29 de abril de 2026" (como en el mockup de Sorteos)
String fmtLongDate(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '—';
  return '${_weekdays[d.weekday - 1]}, ${d.day} de ${_months[d.month - 1]} de ${d.year}';
}

String fmtDateTime(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '—';
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

/// Reloj con segundos: 20:05:32 -> '8:05:32 p. m.' (12 horas) o '20:05:32' (24 horas).
String fmtClock(DateTime d, {bool h24 = false}) {
  if (h24) return '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h12:${two(d.minute)}:${two(d.second)} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

/// Hora con segundos de una fecha de la API (por ejemplo, la de un movimiento); '—' si no hay.
String fmtClockOf(dynamic v, {bool h24 = false}) {
  final d = parseDate(v);
  return d == null ? '—' : fmtClock(d, h24: h24);
}

String fmtTime(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '—';
  return '${two(d.hour)}:${two(d.minute)}';
}

/// 150000 -> "$150.000"
String fmtMoney(dynamic v) {
  final n = asDouble(v).round();
  final s = n.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return '${n < 0 ? '-' : ''}\$$buf';
}

/// DateTime -> "AAAA-MM-DD" para la API
String isoDate(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

String normalizePlate(String p) => p.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

String roleLabel(String role) {
  switch (role) {
    case 'admin':
      return 'Administrador';
    case 'guarda':
      return 'Guarda de seguridad';
    case 'residente':
      return 'Residente';
    default:
      return role;
  }
}
