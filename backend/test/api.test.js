// Pruebas de integración contra una base PostgreSQL real.
// Uso: DATABASE_URL=postgres://.../parqueadero_test npm test
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { rm } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

process.env.NODE_ENV = 'test';
process.env.JWT_SECRET = 'secreto-de-pruebas';
process.env.BACKUP_DIR = path.join(process.env.TMPDIR || '/tmp', 'parq-test-backups');
process.env.PLATE_READER_KEY = 'lector-123';
if (!process.env.DATABASE_URL) process.env.DATABASE_URL = 'postgres://postgres@127.0.0.1:5432/parqueadero_test';

// Servidor que simula la API de Brevo para probar los correos sin enviarlos de verdad
import http from 'node:http';
const sentMails = [];
const brevo = http.createServer((req, res) => {
  let data = '';
  req.on('data', (c) => (data += c));
  req.on('end', () => {
    sentMails.push({ key: req.headers['api-key'], body: JSON.parse(data) });
    res.writeHead(201, { 'Content-Type': 'application/json' });
    res.end('{"messageId":"<prueba>"}');
  });
});
await new Promise((r) => brevo.listen(0, '127.0.0.1', r));
process.env.BREVO_API_KEY = 'clave-brevo-prueba';
process.env.BREVO_API_URL = `http://127.0.0.1:${brevo.address().port}/v3/smtp/email`;
process.env.EMAIL_FROM = 'parqueadero@prueba.co';
process.env.EMAIL_ADMINS = 'admin1@prueba.co, admin2@prueba.co';
process.env.EMAIL_DELAY_MS = '20';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
execFileSync('node', ['scripts/migrate.js', '--reset'], { cwd: root, env: process.env, stdio: 'ignore' });
execFileSync('node', ['scripts/seed.js'], { cwd: root, env: process.env, stdio: 'ignore' });

const { createServer } = await import('../src/app.js');
const { sql } = await import('../src/db.js');
const { computeIpa, drawOrder, matchSpots } = await import('../src/services/draw.js');

let server;
let base;
const tokens = {};

async function api(method, url, body, who = 'admin', headers = {}) {
  const res = await fetch(base + url, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(who && tokens[who] ? { Authorization: `Bearer ${tokens[who]}` } : {}),
      ...headers,
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let data;
  try {
    data = JSON.parse(text);
  } catch {
    data = text;
  }
  return { status: res.status, data };
}

before(async () => {
  server = createServer();
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  base = `http://127.0.0.1:${server.address().port}`;
  for (const [who, user, pw] of [
    ['admin', 'admin', 'admin123'],
    ['guarda', 'guarda', 'guarda123'],
    ['res', 'casa150', 'residente123'], ['admin2', 'acardona', 'admin123'],
  ]) {
    const { status, data } = await api('POST', '/auth/login', { username: user, password: pw }, null);
    assert.equal(status, 200, `login ${user}`);
    tokens[who] = data.token;
  }
});

after(async () => {
  server.closeAllConnections?.();
  server.close();
  await sql.end({ timeout: 2 });
});

test('fórmula IPA = (Te + Pa + Hn) / (Cu + 1)', () => {
  assert.equal(computeIpa({ te: 6, pa: 2, hn: 4, cu: 0 }), 12);
  assert.equal(computeIpa({ te: 6, pa: 2, hn: 4, cu: 2 }), 4);
  assert.equal(computeIpa({ te: 1, pa: 0, hn: 1, cu: 2 }), 0.667);
});

test('sorteo por prioridad respeta el IPA y las celdas para discapacidad', () => {
  const el = [
    { resident_id: 1, ipa: 1, has_disability: false },
    { resident_id: 2, ipa: 9, has_disability: false },
    { resident_id: 3, ipa: 5, has_disability: true },
  ];
  const order = drawOrder(el, 'prioridad');
  assert.deepEqual(order.map((e) => e.resident_id), [2, 3, 1]);
  const { proposal, waitlist } = matchSpots(order, [
    { id: 10, code: 'D01', is_disabled_spot: true },
    { id: 11, code: 'D02', is_disabled_spot: false },
  ]);
  assert.equal(proposal.find((p) => p.resident_id === 3).spot.code, 'D01');
  assert.equal(proposal.find((p) => p.resident_id === 2).spot.code, 'D02');
  assert.deepEqual(waitlist.map((w) => w.resident_id), [1]);
});

test('sorteo ponderado incluye a todos sin repetir', () => {
  const el = Array.from({ length: 30 }, (_, i) => ({ resident_id: i + 1, ipa: i % 5 }));
  const order = drawOrder(el, 'ponderado');
  assert.equal(new Set(order.map((e) => e.resident_id)).size, 30);
});

test('login incorrecto, bloqueo tras 5 intentos y límites de uso', async () => {
  for (let i = 0; i < 4; i++) {
    const r = await api('POST', '/auth/login', { username: 'casa101', password: 'mala' }, null);
    assert.equal(r.status, 401);
  }
  const r5 = await api('POST', '/auth/login', { username: 'casa101', password: 'mala' }, null);
  assert.equal(r5.status, 423);
  const ok = await api('POST', '/auth/login', { username: 'casa101', password: 'residente123' }, null);
  assert.equal(ok.status, 423, 'sigue bloqueado aunque la clave sea correcta');
  const users = await api('GET', '/users');
  // Las cuentas de las casas salen en orden natural: casa1, casa2, casa3… y no casa1, casa10, casa100
  const casas = users.data.filter((u) => /^casa\d+$/.test(u.username)).map((u) => Number(u.username.slice(4)));
  assert.deepEqual(casas.slice(0, 12), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]);
  assert.deepEqual(casas, [...casas].sort((x, y) => x - y));
  const jp = users.data.find((u) => u.username === 'casa101');
  assert.equal(jp.is_blocked, true);
  const reset = await api('POST', `/users/${jp.id}/reset-password`, {});
  assert.equal(reset.status, 200);
  const again = await api('POST', '/auth/login', { username: 'casa101', password: reset.data.temporary_password }, null);
  assert.equal(again.status, 200);
  assert.equal(again.data.user.must_change_password, true);

  // «¿Olvidó su contraseña?»: pedirlo varias veces seguidas avisa a la administración una sola vez
  for (let i = 0; i < 3; i++) {
    const f = await api('POST', '/auth/forgot', { username: 'casa102' }, null);
    assert.equal(f.status, 200);
  }
  const [{ n }] = await sql`SELECT count(*)::int AS n FROM auditoria a JOIN cuenta_usuario c ON c.id = a.cuenta_usuario_id
    WHERE c.usuario = 'casa102' AND a.accion = 'solicitud_recuperacion' AND a.realizado_en > now() - interval '15 minutes'`;
  assert.equal(n, 1, 'una sola solicitud cada 15 minutos');
  // Desde un mismo equipo, más de 5 solicitudes en 15 minutos se frenan
  const f4 = await api('POST', '/auth/forgot', { username: 'casa103' }, null);
  const f5 = await api('POST', '/auth/forgot', { username: 'casa104' }, null);
  const f6 = await api('POST', '/auth/forgot', { username: 'casa105' }, null);
  assert.deepEqual([f4.status, f5.status, f6.status], [200, 200, 429]);

  // Límite de intentos por equipo (se prueba la regla directamente para no frenar el resto de las pruebas)
  const { allow, isLimited, resetLimits } = await import('../src/services/ratelimit.js');
  const t0 = 1_000_000;
  for (let i = 0; i < 3; i++) assert.equal(allow('prueba', 3, 60_000, t0 + i), true);
  assert.equal(allow('prueba', 3, 60_000, t0 + 10), false, 'el cuarto intento se frena');
  assert.equal(isLimited('prueba', 3, 60_000, t0 + 61_000), false, 'pasada la ventana se puede de nuevo');
  resetLimits();
});

test('los autores tienen rol de administrador', async () => {
  const users = await api('GET', '/users', null, 'admin2');
  assert.equal(users.status, 200);
  for (const u of ['mpinilla', 'acardona', 'jmontoya']) {
    assert.equal(users.data.find((x) => x.username === u).role, 'admin', u);
  }
});

test('control de acceso por roles', async () => {
  assert.equal((await api('GET', '/users', null, 'guarda')).status, 403);
  assert.equal((await api('GET', '/residents', null, 'res')).status, 403);
  assert.equal((await api('GET', '/residents', null, null)).status, 401);
  assert.equal((await api('GET', '/dashboard', null, 'guarda')).status, 200);
});

test('CRUD de residentes y vehículos con búsqueda', async () => {
  const c = await api('POST', '/residents', {
    full_name: 'Prueba Uno',
    document_number: '999000111',
    house_number: '299',
    vehicle: { plate: 'prb-123', type: 'carro' },
    account: { username: 'prueba1', password: 'secreta1' },
  });
  assert.equal(c.status, 201, JSON.stringify(c.data));
  assert.equal(c.data.vehicles[0].plate, 'PRB123');
  assert.equal(c.data.house, '299');
  const out = await api('POST', '/residents', { full_name: 'X', document_number: '55', house_number: '301' });
  assert.equal(out.status, 400, 'casa fuera del rango 1-300');
  const dup = await api('POST', '/residents', { full_name: 'X', document_number: '999000111', house_number: '1' });
  assert.equal(dup.status, 409);
  const search = await api('GET', '/residents?q=PRB123');
  assert.equal(search.data.length, 1);
  const upd = await api('PUT', `/residents/${c.data.id}`, { debt: 50000, phone: '3001234567' });
  assert.equal(Number(upd.data.debt), 50000);
  const v = await api('POST', `/residents/${c.data.id}/vehicles`, { plate: 'MOT12A', type: 'moto' });
  assert.equal(v.status, 201);
  const bad = await api('POST', `/residents/${c.data.id}/vehicles`, { plate: '!!' });
  assert.equal(bad.status, 400);
  const detail = await api('GET', `/residents/${c.data.id}`);
  assert.equal(detail.data.vehicles.length, 2);
  // Filtro «Con deuda» y «Marcar al día»
  const debtors = await api('GET', '/residents?filter=deuda');
  assert.ok(debtors.data.length >= 1 && debtors.data.every((r) => Number(r.debt) > 0));
  assert.ok(debtors.data.some((r) => r.id === c.data.id));
  assert.equal((await api('POST', `/residents/${c.data.id}/paid`, {}, 'guarda')).status, 403);
  const paid = await api('POST', `/residents/${c.data.id}/paid`, {});
  assert.equal(paid.status, 200, JSON.stringify(paid.data));
  assert.equal(Number(paid.data.debt), 0);
  assert.equal((await api('POST', `/residents/${c.data.id}/paid`, {})).status, 400, 'ya estaba al día');
  const [log] = await sql`SELECT detalles FROM auditoria WHERE accion = 'marcar_al_dia' AND entidad_id = ${c.data.id}`;
  assert.equal(Number(log.details?.deuda_anterior ?? log.detalles?.deuda_anterior), 50000);
  const [aviso] = await sql`
    SELECT n.titulo FROM notificacion n JOIN cuenta_usuario u ON u.id = n.cuenta_usuario_id
    WHERE u.residente_id = ${c.data.id} ORDER BY n.id DESC LIMIT 1`;
  assert.equal(aviso.title ?? aviso.titulo, 'Su cuenta quedó al día');
  // Sugerencias de placa del control de acceso: primero las que empiezan igual
  const sug = await api('GET', '/vehicles?plate=PRB&limit=3', null, 'guarda');
  assert.equal(sug.status, 200);
  assert.ok(sug.data.length <= 3);
  assert.equal(sug.data[0].plate, 'PRB123');
});

test('mapa de celdas y resumen', async () => {
  const spots = await api('GET', '/spots', null, 'guarda');
  assert.equal(spots.data.length, 50);
  assert.ok(spots.data.some((s) => s.state === 'ocupada'));
  const resSpots = await api('GET', '/spots', null, 'res');
  assert.equal(resSpots.data[0].resident_name, undefined, 'el residente no ve datos de otros');
  const bulk = await api('POST', '/spots/bulk', { prefix: 'M', from: 1, to: 3 });
  assert.equal(bulk.data.created, 3);
  // Si quien tiene celda entra en deuda: aviso a la administración y la deuda se ve en el mapa (solo admin)
  const assigned = spots.data.find((s) => s.residente_id ?? s.resident_id);
  const rid = assigned.residente_id ?? assigned.resident_id;
  const prev = Number((await api('GET', `/residents/${rid}`)).data.debt);
  if (prev > 0) await api('PUT', `/residents/${rid}`, { debt: 0 });
  await api('PUT', `/residents/${rid}`, { debt: 218200 });
  const [aviso] = await sql`SELECT cuerpo FROM notificacion WHERE titulo = 'Residente con celda entró en deuda' ORDER BY id DESC LIMIT 1`;
  assert.ok(aviso, 'se avisa a la administración');
  assert.match(aviso.body ?? aviso.cuerpo, new RegExp(`celda ${assigned.code}.*218\\.200`));
  const adminMap = await api('GET', '/spots');
  assert.equal(Number(adminMap.data.find((s) => s.id === assigned.id).resident_debt), 218200);
  const guardMap = await api('GET', '/spots', null, 'guarda');
  assert.equal(guardMap.data.find((s) => s.id === assigned.id).resident_debt, undefined);
  await api('PUT', `/residents/${rid}`, { debt: prev });
});

test('eliminar celdas: sin historial de una vez; con historial solo confirmando', async () => {
  const z = await api('POST', '/spots/bulk', { prefix: 'Z', from: 1, to: 3 });
  assert.equal(z.data.created, 3);
  const all = await api('GET', '/spots');
  const z01 = all.data.find((s) => s.code === 'Z01');
  // El guarda no puede eliminar celdas
  assert.equal((await api('DELETE', `/spots/${z01.id}`, null, 'guarda')).status, 403);
  const del = await api('DELETE', `/spots/${z01.id}`);
  assert.equal(del.status, 200);
  assert.equal((await api('DELETE', `/spots/${z01.id}`)).status, 404);
  // Una celda asignada en el ciclo actual nunca se elimina, ni siquiera confirmando
  const used = all.data.find((s) => s.assignment_id && !s.is_occupied);
  assert.ok(used, 'hay una celda asignada');
  const blocked = await api('DELETE', `/spots/${used.id}`);
  assert.equal(blocked.status, 409);
  assert.match(blocked.data.error, /Cancele esa asignación/);
  assert.equal((await api('DELETE', `/spots/${used.id}?force=1`)).status, 409);
  const busy = all.data.find((s) => s.is_occupied);
  const busyDel = await api('DELETE', `/spots/${busy.id}?force=1`);
  assert.equal(busyDel.status, 409);
  assert.match(busyDel.data.error, /ocupada en este momento/);
  // Una celda con historial (asignación cancelada y una entrada): la API avisa qué tiene
  // y, si el administrador confirma, la borra junto con su historial
  const old = await api('POST', '/spots', { code: 'Z09' });
  await sql`
    INSERT INTO asignacion (ciclo_id, residente_id, vehiculo_id, celda_id, metodo, estado)
    SELECT ciclo_id, residente_id, vehiculo_id, ${old.data.id}, 'manual', 'cancelada'
    FROM asignacion WHERE id = ${used.assignment_id}`;
  await sql`
    INSERT INTO movimiento_vehiculo (placa, vehiculo_id, celda_id, tipo, autorizado)
    SELECT v.placa, v.id, ${old.data.id}, 'entrada', TRUE
    FROM asignacion a JOIN vehiculo v ON v.id = a.vehiculo_id WHERE a.id = ${used.assignment_id}`;
  const warn = await api('DELETE', `/spots/${old.data.id}`);
  assert.equal(warn.status, 409);
  assert.equal(warn.data.details.code, 'tiene_historial');
  assert.match(warn.data.error, /1 asignación .*1 entrada o salida/s);
  assert.equal((await api('DELETE', `/spots/${old.data.id}?force=1`, null, 'guarda')).status, 403);
  const forced = await api('DELETE', `/spots/${old.data.id}?force=1`);
  assert.equal(forced.status, 200, JSON.stringify(forced.data));
  assert.deepEqual(forced.data.deleted_history, { assignments: 1, movements: 1 });
  const [{ n }] = await sql`SELECT count(*)::int AS n FROM asignacion WHERE celda_id = ${old.data.id}`;
  assert.equal(n, 0);
  const [log] = await sql`SELECT accion FROM auditoria WHERE accion = 'eliminar_celda_con_historial'`;
  assert.ok(log, 'queda en la auditoría');
  // Por rango: elimina Z02 y Z03 y no toca las celdas con historial
  const range = await api('POST', '/spots/bulk-delete', { prefix: 'Z', from: 1, to: 3 });
  assert.equal(range.data.deleted, 2);
  assert.equal(range.data.kept, 0);
  const [, pre, num] = used.code.match(/^(\D*)(\d+)$/);
  const keep = await api('POST', '/spots/bulk-delete', { prefix: pre, from: Number(num), to: Number(num) });
  assert.equal(keep.data.deleted, 0);
  assert.equal(keep.data.kept, 1, 'la celda usada se conserva');
  const after = await api('GET', '/spots');
  assert.ok(after.data.some((s) => s.id === used.id));
  assert.ok(!after.data.some((s) => s.code.startsWith('Z')));
});

test('eliminar residentes, vehículos, usuarios y ciclos creados por error', async () => {
  // Residente nuevo con cuenta y vehículo: se puede eliminar porque nunca se ha usado
  const c = await api('POST', '/residents', {
    full_name: 'Registro Equivocado',
    document_number: '888000222',
    house_number: '298',
    vehicle: { plate: 'ERR111', type: 'carro' },
    account: { username: 'equivocado', password: 'secreta1' },
  });
  assert.equal(c.status, 201, JSON.stringify(c.data));
  const v2 = await api('POST', `/residents/${c.data.id}/vehicles`, { plate: 'ERR222', type: 'moto' });
  assert.equal((await api('DELETE', `/vehicles/${v2.data.id}/permanent`, null, 'guarda')).status, 403);
  assert.equal((await api('DELETE', `/vehicles/${v2.data.id}/permanent`)).status, 200);
  assert.equal((await api('DELETE', `/residents/${c.data.id}/permanent`)).status, 200);
  assert.equal((await api('GET', `/residents/${c.data.id}`)).status, 404);
  const [acc] = await sql`SELECT id FROM cuenta_usuario WHERE usuario = 'equivocado'`;
  assert.equal(acc, undefined, 'la cuenta del residente también se elimina');

  // Un residente o vehículo con asignaciones no se elimina: se debe inactivar o retirar
  const [used] = await sql`SELECT residente_id, vehiculo_id FROM asignacion LIMIT 1`;
  assert.equal((await api('DELETE', `/residents/${used.resident_id}/permanent`)).status, 409);
  assert.equal((await api('DELETE', `/vehicles/${used.vehicle_id}/permanent`)).status, 409);

  // Usuarios: se elimina una cuenta que nunca ingresó; no la propia ni una que ya ingresó
  const u = await api('POST', '/users', { username: 'guarda.error', password: 'secreta1', role: 'guarda', full_name: 'Guarda Error' });
  assert.equal(u.status, 201, JSON.stringify(u.data));
  assert.equal((await api('DELETE', `/users/${u.data.id}`)).status, 200);
  const users = await api('GET', '/users');
  const me = users.data.find((x) => x.username === 'admin');
  const guard = users.data.find((x) => x.username === 'guarda');
  assert.equal((await api('DELETE', `/users/${me.id}`)).status, 400);
  assert.equal((await api('DELETE', `/users/${guard.id}`)).status, 409);

  // Ciclos: solo los planeados sin asignaciones
  const cy = await api('POST', '/cycles', { name: 'Ciclo por error', start_date: '2031-01-01', end_date: '2031-03-01' });
  assert.equal(cy.status, 201, JSON.stringify(cy.data));
  assert.equal((await api('DELETE', `/cycles/${cy.data.id}`)).status, 200);
  const cycles = await api('GET', '/cycles');
  const active = cycles.data.find((x) => x.status === 'activo');
  assert.equal((await api('DELETE', `/cycles/${active.id}`)).status, 409);
});

test('entrada autorizada, doble entrada, salida e ingreso no autorizado', async () => {
  const cyc = await api('GET', '/cycles');
  const active = cyc.data.find((c) => c.status === 'activo');
  const detail = await api('GET', `/cycles/${active.id}`);
  const parked = await sql`SELECT DISTINCT placa FROM movimiento_vehiculo`;
  const free = detail.data.assignment_list.find((a) => !parked.some((p) => p.plate === a.plate));
  assert.ok(free, 'hay un asignado fuera del conjunto');

  const check = await api('GET', `/movements/check/${free.plate}`, null, 'guarda');
  assert.equal(check.data.can_enter, true);

  const e1 = await api('POST', '/movements', { plate: free.plate.toLowerCase(), type: 'entrada' }, 'guarda');
  assert.equal(e1.status, 201);
  assert.equal(e1.data.authorized, true);
  assert.equal(e1.data.spot_code, free.spot_code);

  const e2 = await api('POST', '/movements', { plate: free.plate, type: 'entrada' }, 'guarda');
  assert.equal(e2.status, 409);

  // Un segundo carro de la misma casa (por ejemplo, de un familiar) no entra si la celda ya está ocupada
  const fam = await api('POST', `/residents/${free.resident_id}/vehicles`, { plate: 'FAM123', type: 'carro' });
  assert.equal(fam.status, 201, JSON.stringify(fam.data));
  const e3 = await api('POST', '/movements', { plate: 'FAM123', type: 'entrada' }, 'guarda');
  assert.equal(e3.status, 201);
  assert.equal(e3.data.authorized, false);
  assert.ok(e3.data.reason.includes('ya está ocupada'), e3.data.reason);

  const s1 = await api('POST', '/movements', { plate: free.plate, type: 'salida' }, 'guarda');
  assert.equal(s1.status, 201);

  // Cuando sale el primero, el carro del familiar sí puede entrar a la celda de la casa
  const e4 = await api('POST', '/movements', { plate: 'FAM123', type: 'entrada' }, 'guarda');
  assert.equal(e4.data.authorized, true);
  assert.equal(e4.data.spot_code, free.spot_code);
  assert.equal((await api('POST', '/movements', { plate: 'FAM123', type: 'salida' }, 'guarda')).status, 201);

  // Filtros de Movimientos: Autorizados solo trae permitidos y Rechazados solo rechazados
  const soloOk = await api('GET', '/movements?authorized=true&limit=500');
  assert.ok(soloOk.data.length > 0 && soloOk.data.every((m) => m.authorized === true));
  const soloNo = await api('GET', '/movements?authorized=false&limit=500');
  assert.ok(soloNo.data.length > 0 && soloNo.data.every((m) => m.authorized === false));
  const todos = await api('GET', '/movements?limit=500');
  assert.equal(todos.data.length, soloOk.data.length + soloNo.data.length);
  const [spot] = await sql`SELECT ocupada FROM celda WHERE codigo = ${free.spot_code}`;
  assert.equal(spot.is_occupied, false);

  const bad = await api('POST', '/movements', { plate: 'ZZZ999', type: 'entrada' }, 'guarda');
  assert.equal(bad.data.authorized, false);
  const notif = await api('GET', '/notifications');
  assert.ok(notif.data.items.some((n) => n.title.includes('ZZZ999')));

  // Borrar notificaciones: una, solo las leídas o todas; nadie borra las de otro usuario
  const one = notif.data.items.find((n) => n.title.includes('ZZZ999'));
  assert.equal((await api('DELETE', `/notifications/${one.id}`, null, 'guarda')).status, 404);
  assert.equal((await api('DELETE', `/notifications/${one.id}`)).status, 200);
  assert.ok(!(await api('GET', '/notifications')).data.items.some((n) => n.id === one.id));
  await api('POST', '/notifications/read-all');
  const readDel = await api('DELETE', '/notifications?only=read');
  assert.equal(readDel.status, 200);
  assert.equal((await api('GET', '/notifications')).data.items.filter((n) => n.read_at).length, 0);
  assert.equal((await api('DELETE', '/notifications')).status, 200);
  assert.equal((await api('GET', '/notifications')).data.items.length, 0);

  const reader = await api('POST', '/movements/reader', { plate: free.plate, type: 'entrada' }, null, { 'X-Device-Key': 'lector-123' });
  assert.equal(reader.status, 201);
  assert.equal(reader.data.movement.source, 'lector');
  const readerBad = await api('POST', '/movements/reader', { plate: free.plate, type: 'salida' }, null, { 'X-Device-Key': 'x' });
  assert.equal(readerBad.status, 401);
});

test('sorteo del próximo ciclo: preview, reglas de elegibilidad y confirmación', async () => {
  const cyc = await api('GET', '/cycles');
  const next = cyc.data.find((c) => c.status === 'planeado');
  const active = cyc.data.find((c) => c.status === 'activo');
  const pv = await api('POST', `/cycles/${next.id}/draw/preview`, { mode: 'prioridad' });
  assert.equal(pv.status, 200, JSON.stringify(pv.data));
  assert.ok(pv.data.proposal.length > 0);
  assert.ok(pv.data.proposal.length <= pv.data.spots_available);

  // Nadie que tenga parqueadero en el ciclo activo (ciclo anterior al sorteado) puede repetir
  const activeDetail = await api('GET', `/cycles/${active.id}`);
  const activeResidents = new Set(activeDetail.data.assignment_list.map((a) => a.resident_id));
  assert.ok(pv.data.proposal.every((p) => !activeResidents.has(p.resident_id)));
  assert.ok(pv.data.excluded.some((x) => x.reasons.includes('Usó el parqueadero en el ciclo anterior')));
  assert.ok(pv.data.excluded.some((x) => x.reasons.includes('Tiene deuda con la administración')));
  assert.ok(pv.data.excluded.some((x) => x.reasons.includes('No tiene vehículo activo registrado')));

  // El orden de prioridad es no creciente en IPA
  const ipas = pv.data.proposal.map((p) => p.ipa);
  assert.deepEqual(ipas, [...ipas].sort((a, b) => b - a));

  // La asignación manual aplica la misma regla: quien usó el ciclo anterior no repite,
  // salvo una excepción con motivo, que queda registrada.
  const repeated = [...activeResidents][0];
  const freeSpot = pv.data.proposal[0].parking_spot_id;
  const blocked = await api('POST', '/assignments', { cycle_id: next.id, resident_id: repeated, parking_spot_id: freeSpot });
  assert.equal(blocked.status, 409, JSON.stringify(blocked.data));
  assert.equal(blocked.data.details.code, 'requiere_excepcion');
  assert.ok(blocked.data.details.problems.includes('ciclo_anterior'));
  const noReason = await api('POST', '/assignments', { cycle_id: next.id, resident_id: repeated, parking_spot_id: freeSpot, force: true });
  assert.equal(noReason.status, 400);
  const forced = await api('POST', '/assignments', {
    cycle_id: next.id, resident_id: repeated, parking_spot_id: freeSpot, force: true, reason: 'Caso de prueba',
  });
  assert.equal(forced.status, 201, JSON.stringify(forced.data));
  assert.ok(String(forced.data.notes).includes('Caso de prueba'));
  const canceled = await api('POST', `/assignments/${forced.data.id}/cancel`, { reason: 'prueba' });
  assert.equal(canceled.status, 200, JSON.stringify(canceled.data));

  // Quien tiene deuda tampoco recibe celda a mano, salvo excepción con motivo
  const [debtor] = await sql`
    SELECT r.id FROM residente r JOIN vehiculo v ON v.residente_id = r.id AND v.activo
    WHERE r.deuda > 0 AND r.estado = 'activo' LIMIT 1`;
  const withDebt = await api('POST', '/assignments', { cycle_id: next.id, resident_id: debtor.id, parking_spot_id: freeSpot });
  assert.equal(withDebt.status, 409, JSON.stringify(withDebt.data));
  assert.ok(withDebt.data.details.problems.includes('deuda'));
  assert.ok(withDebt.data.error.includes('deuda de $'), withDebt.data.error);

  // Confirmar la propuesta tal como la vio el administrador
  const proposal = pv.data.proposal.map((p) => ({ resident_id: p.resident_id, parking_spot_id: p.parking_spot_id }));
  const conf = await api('POST', `/cycles/${next.id}/draw`, { mode: 'prioridad', proposal });
  assert.equal(conf.status, 201, JSON.stringify(conf.data));
  assert.equal(conf.data.assigned.length, proposal.length);

  // No se puede asignar dos veces la misma celda
  const again = await api('POST', `/cycles/${next.id}/draw`, { proposal: [proposal[0]] });
  assert.equal(again.status, 400);
});

test('vista del residente', async () => {
  const me = await api('GET', '/me/summary', null, 'res');
  assert.equal(me.status, 200, JSON.stringify(me.data));
  assert.equal(me.data.resident.full_name, 'Mauricio Salazar');
  assert.ok(['ACTIVO', 'INACTIVO', 'PRÓXIMO'].includes(me.data.turn_status));
  assert.ok(me.data.vehicles.length >= 1);
  assert.ok(['propietario', 'arrendatario'].includes(me.data.resident.resident_type));
});

test('reportes JSON y CSV, auditoría, dashboard y respaldo', async () => {
  for (const t of ['ocupacion', 'ciclos', 'asignaciones', 'movimientos']) {
    const r = await api('GET', `/reports/${t}`);
    assert.equal(r.status, 200, `${t}: ${JSON.stringify(r.data)}`);
    assert.ok(Array.isArray(r.data.rows));
  }
  // El historial de asignaciones dice si cada residente es propietario o arrendatario
  const asig = await api('GET', '/reports/asignaciones');
  assert.ok(asig.data.columns.some((c) => c.key === 'resident_type'));
  assert.ok(asig.data.rows.every((row) => ['Propietario', 'Arrendatario'].includes(row.resident_type)));
  const csv = await api('GET', '/reports/movimientos?format=csv');
  assert.equal(typeof csv.data, 'string');
  assert.ok(csv.data.includes('Placa'));
  for (const [fmt, magic, type] of [['pdf', '%PDF', 'application/pdf'], ['xlsx', 'PK', 'spreadsheetml']]) {
    for (const t of ['ocupacion', 'ciclos', 'asignaciones', 'movimientos']) {
      const res = await fetch(`${base}/reports/${t}?format=${fmt}`, { headers: { Authorization: `Bearer ${tokens.admin}` } });
      assert.equal(res.status, 200, `${t}.${fmt}`);
      assert.ok(res.headers.get('content-type').includes(type));
      assert.ok(res.headers.get('content-disposition').includes(`.${fmt}`));
      const buf = Buffer.from(await res.arrayBuffer());
      assert.equal(buf.subarray(0, magic.length).toString('latin1'), magic, `${t}.${fmt} firma`);
      if (process.env.EXPORT_DIR) (await import('node:fs')).writeFileSync(`${process.env.EXPORT_DIR}/${t}.${fmt}`, buf);
    }
  }
  const bad = await api('GET', '/reports/movimientos?format=doc');
  assert.equal(bad.status, 400);

  const dash = await api('GET', '/dashboard');
  // Los días van en hora de Colombia: el último día de la gráfica es hoy en Bogotá
  const hoyBogota = new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Bogota' }).format(new Date());
  assert.equal(dash.data.entries_last_7_days.at(-1).day, hoyBogota);
  assert.equal(dash.data.spots.total, 53);
  assert.equal(dash.data.entries_last_7_days.length, 7);

  const audit = await api('GET', '/audit?action=sorteo');
  assert.ok(audit.data.length >= 1);

  const b = await api('POST', '/backups', {});
  assert.equal(b.status, 201);
  assert.equal(b.data.status, 'ok');
  const dl = await fetch(`${base}/backups/${b.data.id}/download`, { headers: { Authorization: `Bearer ${tokens.admin}` } });
  // Llega como archivo: la app lo guarda sin confundirlo con un error de la API
  assert.equal(dl.headers.get('content-type'), 'application/octet-stream');
  const json = await dl.json();
  assert.ok(json.tables.residente.length >= 300);

  // El respaldo queda guardado en la base de datos: se puede descargar aunque se borre
  // el disco del servidor (como pasa en Render gratuito al reiniciarse)
  await rm(process.env.BACKUP_DIR, { recursive: true, force: true });
  const list = await api('GET', '/backups');
  assert.equal(list.data.find((x) => x.id === b.data.id).in_cloud, true);
  const dl2 = await fetch(`${base}/backups/${b.data.id}/download`, { headers: { Authorization: `Bearer ${tokens.admin}` } });
  assert.equal(dl2.status, 200);
  assert.ok((await dl2.json()).tables.residente.length >= 300);

  // El mismo respaldo en Excel, para leerlo (una hoja por tabla, sin contraseñas cifradas)
  const xl = await fetch(`${base}/backups/${b.data.id}/download?format=xlsx`, { headers: { Authorization: `Bearer ${tokens.admin}` } });
  assert.equal(xl.status, 200);
  assert.ok(xl.headers.get('content-disposition').includes('.xlsx'));
  const bytes = Buffer.from(await xl.arrayBuffer());
  assert.equal(bytes.subarray(0, 2).toString(), 'PK');

  // Respaldo automático por fecha: no repite si el último es reciente; sí lo hace si ya pasó un día
  // (en Render gratuito el servidor se apaga, así que no se puede esperar un temporizador de 24 h)
  const { runDueBackup } = await import('../src/services/backup.js');
  assert.equal(await runDueBackup(), null);
  await sql`UPDATE respaldo SET creado_en = now() - interval '25 hours'`;
  const due = await runDueBackup();
  assert.equal(due.status, 'ok');
  assert.equal(due.trigger, 'automatico');
  assert.equal(await runDueBackup(), null);

  // Llega al correo de la administración; si el correo falla, el motivo queda en el respaldo
  await new Promise((r) => setTimeout(r, 300));
  const mailed = sentMails.find((m) => m.body.subject.startsWith('Respaldo del parqueadero'));
  assert.ok(mailed && mailed.body.attachment.length === 2);
  const [okRow] = await sql`SELECT enviado_correo_en, error FROM respaldo WHERE id = ${due.id}`;
  assert.ok(okRow.backup_emailed_at);
  const prevAdmins = process.env.EMAIL_ADMINS;
  process.env.EMAIL_ADMINS = '';
  const noMail = await api('POST', '/backups', {});
  await new Promise((r) => setTimeout(r, 200));
  process.env.EMAIL_ADMINS = prevAdmins;
  const [errRow] = await sql`SELECT error FROM respaldo WHERE id = ${noMail.data.id}`;
  assert.match(errRow.error, /No se envió por correo: Falta configurar EMAIL_ADMINS/);
});

test('aviso de privacidad: se acepta una vez y queda la prueba', async () => {
  const me = await api('GET', '/auth/me', null, 'guarda');
  assert.equal(me.status, 200);
  assert.ok('privacy_accepted_at' in me.data.user);
  const acc = await api('POST', '/auth/privacy/accept', {}, 'guarda');
  assert.equal(acc.status, 200, JSON.stringify(acc.data));
  assert.ok(acc.data.user.privacy_accepted_at);
  // Aceptar otra vez no cambia la fecha original
  const again = await api('POST', '/auth/privacy/accept', {}, 'guarda');
  assert.equal(new Date(again.data.user.privacy_accepted_at).getTime(), new Date(acc.data.user.privacy_accepted_at).getTime());
  const aud = await sql`SELECT count(*)::int AS n FROM auditoria WHERE accion = 'aceptar_privacidad'`;
  assert.ok(aud[0].n >= 2);
  const sinToken = await fetch(`${base}/auth/privacy/accept`, { method: 'POST' });
  assert.equal(sinToken.status, 401);
});

test('auth: ingreso anterior al de la sesión actual', async () => {
  const login = () => fetch(`${base}/auth/login`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'guarda', password: 'guarda123' }),
  }).then((r) => r.json());
  await sql`DELETE FROM auditoria WHERE accion = 'login' AND cuenta_usuario_id = (SELECT id FROM cuenta_usuario WHERE usuario = 'guarda')`;
  const first = await login();
  assert.equal(first.user.previous_login_at, null);
  const second = await login();
  assert.ok(second.user.previous_login_at);
  const me = await fetch(`${base}/auth/me`, { headers: { Authorization: `Bearer ${second.token}` } }).then((r) => r.json());
  assert.equal(new Date(me.user.previous_login_at).getTime(), new Date(second.user.previous_login_at).getTime());
});

test('residentes: propietario o arrendatario', async () => {
  // Los datos de demostración traen de los dos tipos
  const owners = await api('GET', '/residents?filter=propietario');
  const tenants = await api('GET', '/residents?filter=arrendatario');
  assert.ok(owners.data.length > 0 && tenants.data.length > 0);
  assert.ok(tenants.data.every((r) => r.resident_type === 'arrendatario'));
  assert.equal(owners.data.length + tenants.data.length, (await sql`SELECT count(*)::int AS n FROM residente`)[0].n);

  // Al crear sin decirlo queda como propietario; se puede crear como arrendatario
  const t = await api('POST', '/residents', {
    full_name: 'Inquilino Prueba', document_number: '99887766', house_number: '299', resident_type: 'arrendatario',
  });
  assert.equal(t.status, 201);
  assert.equal(t.data.resident_type, 'arrendatario');
  const [h1] = await sql`SELECT habitada_por_propietario FROM vivienda WHERE id = ${t.data.house_id}`;
  assert.equal(h1.is_owner_occupied, false);

  // Se cambia a propietario y la casa vuelve a quedar habitada por su dueño (si nadie más es arrendatario)
  const others = await sql`SELECT count(*)::int AS n FROM residente WHERE vivienda_id = ${t.data.house_id} AND tipo_residente = 'arrendatario' AND id <> ${t.data.id}`;
  const u = await api('PUT', `/residents/${t.data.id}`, { resident_type: 'propietario' });
  assert.equal(u.data.resident_type, 'propietario');
  const [h2] = await sql`SELECT habitada_por_propietario FROM vivienda WHERE id = ${t.data.house_id}`;
  assert.equal(h2.is_owner_occupied, others[0].n === 0);

  const bad = await api('PUT', `/residents/${t.data.id}`, { resident_type: 'visitante' });
  assert.equal(bad.status, 400);
  const del = await api('DELETE', `/residents/${t.data.id}/permanent`);
  assert.equal(del.status, 200);
});

test('ciclos: validación de fechas, cierre y activación', async () => {
  const bad = await api('POST', '/cycles', { name: 'X', start_date: '2030-01-01', end_date: '2030-01-05' });
  assert.equal(bad.status, 400);
  const cyc = await api('GET', '/cycles');
  const active = cyc.data.find((c) => c.status === 'activo');
  const next = cyc.data.find((c) => c.status === 'planeado');
  assert.equal((await api('POST', `/cycles/${next.id}/activate`, {})).status, 409);
  const closed = await api('POST', `/cycles/${active.id}/close`, {});
  assert.equal(closed.status, 200);
  assert.ok(closed.data.released > 0);
  const act = await api('POST', `/cycles/${next.id}/activate`, {});
  assert.equal(act.status, 200);
  assert.equal(act.data.status, 'activo');
});

test('sorteo automático en la fecha programada (una sola vez)', async () => {
  const hace2dias = new Date(Date.now() - 2 * 86400000).toISOString().slice(0, 10);
  // Ciclo con sorteo automático cuya fecha ya pasó
  const auto = await api('POST', '/cycles', {
    name: 'Auto 2030', start_date: '2030-02-01', end_date: '2030-05-01', draw_date: hace2dias, auto_draw: true,
  });
  assert.equal(auto.status, 201, JSON.stringify(auto.data));
  assert.equal(auto.data.auto_draw, true);
  // Ciclo sin sorteo automático: no se debe sortear solo
  const manual = await api('POST', '/cycles', {
    name: 'Manual 2030', start_date: '2030-06-01', end_date: '2030-09-01', draw_date: hace2dias,
  });
  assert.equal(manual.data.auto_draw, false);
  // Sin fecha de sorteo el sorteo automático no queda activo
  const sinFecha = await api('PATCH', `/cycles/${manual.data.id}`, { draw_date: null, auto_draw: true });
  assert.equal(sinFecha.data.auto_draw, false);

  const run = await api('POST', '/cycles/draws/run-scheduled', {});
  assert.equal(run.status, 200, JSON.stringify(run.data));
  assert.deepEqual(run.data.done.map((d) => d.cycle_id), [auto.data.id]);

  const detalle = await api('GET', `/cycles/${auto.data.id}`);
  assert.ok(detalle.data.draw_done_at, 'debe quedar marcado como sorteado');
  assert.equal(detalle.data.assignment_list.length, run.data.done[0].assigned);

  // Segunda revisión: no repite el sorteo
  const again = await api('POST', '/cycles/draws/run-scheduled', {});
  assert.deepEqual(again.data.done, []);

  const aud = await api('GET', '/audit?action=sorteo_automatico');
  assert.ok(aud.data.some((a) => a.entity_id === auto.data.id));
});

test('sorteo automático a la hora elegida y aviso si se reprograma', async () => {
  // Fecha de hoy en Colombia (la hora del sorteo es hora de Colombia)
  const hoy = new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Bogota' }).format(new Date());
  const c = await api('POST', '/cycles', {
    name: 'Hora 2031', start_date: '2031-01-01', end_date: '2031-04-01', draw_date: hoy, draw_time: '23:59', auto_draw: true,
  });
  assert.equal(c.status, 201, JSON.stringify(c.data));
  assert.equal(String(c.data.draw_time).slice(0, 5), '23:59');
  const [aviso] = await sql`SELECT cuerpo FROM notificacion WHERE titulo = 'Nuevo sorteo programado' ORDER BY id DESC LIMIT 1`;
  assert.match(aviso.body, /el \d{2}\/\d{2}\/\d{4} a las 11:59 p\. m\. Recuerde/);

  // Todavía no es la hora: no se sortea
  const antes = await api('POST', '/cycles/draws/run-scheduled', {});
  assert.ok(!antes.data.done.some((d) => d.cycle_id === c.data.id));

  // Se adelanta a las 00:00 de hoy: ya pasó la hora, así que se sortea; y los residentes reciben el aviso
  const p = await api('PATCH', `/cycles/${c.data.id}`, { draw_time: '00:00' });
  assert.equal(p.status, 200, JSON.stringify(p.data));
  const [re] = await sql`SELECT cuerpo FROM notificacion WHERE titulo = 'Sorteo reprogramado' ORDER BY id DESC LIMIT 1`;
  assert.match(re.body, /a las 12:00 a\. m\. Recuerde/);
  assert.ok(!re.body.includes('m..'), 'sin doble punto');
  const ahora = await api('POST', '/cycles/draws/run-scheduled', {});
  assert.ok(ahora.data.done.some((d) => d.cycle_id === c.data.id));

  // Validaciones: hora inválida y sorteo después del inicio del ciclo
  const mala = await api('POST', '/cycles', { name: 'X', start_date: '2031-06-01', end_date: '2031-09-01', draw_date: '2031-05-20', draw_time: '25:00' });
  assert.equal(mala.status, 400);
  const tarde = await api('POST', '/cycles', { name: 'X', start_date: '2031-06-01', end_date: '2031-09-01', draw_date: '2031-06-10' });
  assert.equal(tarde.status, 400);
  // Sin hora queda a las 8:00 a. m., como antes
  const def = await api('POST', '/cycles', { name: 'Def 2031', start_date: '2031-06-01', end_date: '2031-09-01', draw_date: '2031-05-25' });
  assert.equal(String(def.data.draw_time).slice(0, 5), '08:00');
});

test('WebSocket en tiempo real recibe eventos', { skip: typeof WebSocket === 'undefined' && 'requiere Node 22+' }, async () => {
  const ws = new WebSocket(`${base.replace('http', 'ws')}/ws?token=${tokens.guarda}`);
  const events = [];
  await new Promise((resolve, reject) => {
    ws.onopen = resolve;
    ws.onerror = reject;
  });
  ws.onmessage = (m) => events.push(JSON.parse(m.data).event);
  await new Promise((r) => setTimeout(r, 100));
  await api('POST', '/movements', { plate: 'NOEXIS1', type: 'entrada' }, 'guarda');
  await new Promise((r) => setTimeout(r, 300));
  ws.close();
  assert.ok(events.includes('hello'));
  assert.ok(events.includes('movement'));
  assert.ok(events.includes('spots'));
});

test('cambio de contraseña: debe ser segura', async () => {
  // Sin mayúscula ni carácter especial: se rechaza y dice qué falta
  const debil = await api('POST', '/auth/change-password', { current_password: 'residente123', new_password: 'nueva1234' }, 'res');
  assert.equal(debil.status, 400);
  assert.match(debil.data.error, /mayúscula/);
  assert.match(debil.data.error, /carácter especial/);
  const r = await api('POST', '/auth/change-password', { current_password: 'residente123', new_password: 'Nueva#2026' }, 'res');
  assert.equal(r.status, 200);
  const login = await api('POST', '/auth/login', { username: 'casa150', password: 'Nueva#2026' }, null);
  assert.equal(login.status, 200);
});

test('notificaciones por correo: residentes y administración (Brevo)', async () => {
  await new Promise((r) => setTimeout(r, 500));
  assert.ok(sentMails.length > 0, 'se enviaron correos');
  assert.ok(sentMails.every((m) => m.key === 'clave-brevo-prueba' && m.body.sender.email === 'parqueadero@prueba.co'));
  const toResident = sentMails.find((m) => m.body.to[0].email.endsWith('@correo.com'));
  assert.ok(toResident, 'correo a un residente');
  assert.ok(toResident.body.htmlContent.includes(toResident.body.subject.replace(/&/g, '&amp;')) || toResident.body.textContent.includes(toResident.body.subject));
  const toAdmins = sentMails.find((m) => m.body.to.length === 2 && m.body.to[0].email === 'admin1@prueba.co');
  assert.ok(toAdmins, 'alerta a la administración');
  const [{ n }] = await sql`SELECT count(*)::int AS n FROM notificacion WHERE correo_enviado_en IS NOT NULL`;
  assert.ok(n > 0, 'quedó registrada la fecha de envío');
});

test('auditoría automática: alertas, informe semanal y exportación', async () => {
  const { isNightHour, checkNightAdminLogin } = await import('../src/services/alerts.js');
  const { runScheduledAuditReport } = await import('../src/services/auditReport.js');
  const alert = async (tipo) =>
    (await sql`SELECT count(*)::int AS n FROM auditoria WHERE accion = 'alerta_seguridad' AND detalles->>'tipo' = ${tipo}`)[0].n;

  // 1) Ingresos rechazados repetidos de la misma placa: alerta al llegar a 3
  for (let i = 0; i < 3; i++) {
    const m = await api('POST', '/movements', { plate: 'XYZ999', type: 'entrada' }, 'guarda');
    assert.equal(m.data.authorized, false);
  }
  assert.equal(await alert('ingresos_rechazados'), 1);
  const [n1] = await sql`SELECT count(*)::int AS n FROM notificacion WHERE titulo LIKE 'Alerta de seguridad: ingresos rechazados de la placa XYZ999%'`;
  assert.ok(n1.n >= 1, 'la administración recibió la alerta');

  // 2) Eliminaciones seguidas del mismo usuario (las pruebas anteriores ya hicieron más de 5)
  assert.equal(await alert('eliminaciones_seguidas'), 1);

  // 3) Ingreso de un administrador en horario nocturno (hora de Colombia)
  assert.equal(isNightHour(new Date('2026-01-01T04:00:00Z')), true); // 11:00 p. m.
  assert.equal(isNightHour(new Date('2026-01-01T15:00:00Z')), false); // 10:00 a. m.
  const [adm] = await sql`SELECT * FROM cuenta_usuario WHERE usuario = 'admin'`;
  const nightBefore = await alert('ingreso_nocturno'); // puede haber otras si las pruebas corren de noche
  assert.equal(await checkNightAdminLogin(adm, new Date('2026-01-01T04:00:00Z')), true);
  assert.equal(await checkNightAdminLogin(adm, new Date('2026-01-01T15:00:00Z')), false);
  assert.equal(await alert('ingreso_nocturno'), nightBefore + 1);

  // Resumen e informe de auditoría
  const sum = await api('GET', '/audit/summary?days=7');
  assert.ok(sum.data.total > 0);
  assert.ok(sum.data.items.find((i) => i.key === 'eliminaciones').value > 0);
  assert.equal((await api('GET', '/audit/summary', null, 'guarda')).status, 403);
  const rep = await api('POST', '/audit/report', { days: 7 });
  assert.equal(rep.status, 200);
  const [n2] = await sql`SELECT count(*)::int AS n FROM notificacion WHERE categoria = 'informe_auditoria'`;
  assert.ok(n2.n >= 1);

  // Informe semanal automático: una sola vez por semana
  assert.equal(await runScheduledAuditReport(), true);
  assert.equal(await runScheduledAuditReport(), false);
  assert.equal(await runScheduledAuditReport(new Date(Date.now() + 9 * 86_400_000)), true);

  // Exportación de la auditoría a PDF, Excel y CSV
  for (const [fmt, magic] of [['pdf', '%PDF'], ['xlsx', 'PK'], ['csv', 'Fecha y hora']]) {
    const res = await fetch(`${base}/audit?format=${fmt}`, { headers: { Authorization: `Bearer ${tokens.admin}` } });
    assert.equal(res.status, 200, fmt);
    const buf = Buffer.from(await res.arrayBuffer());
    assert.ok(buf.subarray(0, 40).toString('utf8').replace(/^\uFEFF/, '').startsWith(magic), fmt);
  }
  assert.equal((await api('GET', '/audit?format=doc')).status, 400);
});

after(() => brevo.close());

test('lista de revisión: puntos listos, por revisar y que faltan', async () => {
  const res = await api('GET', '/checklist');
  assert.equal(res.status, 200);
  const items = res.data.items;
  const ids = items.map((i) => i.id);
  for (const id of ['servidor', 'celdas', 'residentes', 'ciclo', 'sorteo', 'guardas', 'exceso', 'deudas', 'respaldo', 'correo']) {
    assert.ok(ids.includes(id), `falta el punto ${id}`);
  }
  for (const i of items) assert.ok(['ok', 'revisar', 'falta'].includes(i.status), `${i.id}: ${i.status}`);
  assert.equal(res.data.ok + res.data.revisar + res.data.falta, items.length);
  assert.equal(items.find((i) => i.id === 'servidor').status, 'ok');
  assert.equal(items.find((i) => i.id === 'celdas').status, 'ok');
  // Los puntos que no están listos dicen a qué sección ir a arreglarlos (salvo el correo, que es configuración)
  for (const i of items.filter((x) => x.status !== 'ok' && x.id !== 'correo')) assert.ok(i.section, `${i.id} sin sección`);
  // Solo la administración puede verla
  assert.equal((await api('GET', '/checklist', null, 'guarda')).status, 403);
});

test('restaurar un respaldo en otra base deja los mismos datos', async () => {
  const postgres = (await import('postgres')).default;
  const { readFile } = await import('node:fs/promises');
  const { BACKUP_TABLES } = await import('../src/services/backup.js');
  const { restoreInto, readBackupBuffer } = await import('../scripts/restaurar.js');
  const { zipOne } = await import('../src/services/zip.js');
  // Un respaldo igual al que genera el sistema, pasado por el .zip del correo
  const backup = { generated_at: new Date().toISOString(), version: 2, tables: {} };
  for (const t of BACKUP_TABLES) {
    backup.tables[t] = (await sql`SELECT row_to_json(x) AS fila FROM ${sql(t)} x ORDER BY x.id`).map((r) => r.fila);
  }
  const leido = readBackupBuffer(zipOne('respaldo.json', Buffer.from(JSON.stringify(backup))), 'respaldo.zip');
  // Base nueva y vacía, con el mismo esquema
  const url = new URL(process.env.DATABASE_URL);
  const nombre = `${url.pathname.slice(1)}_restaurar`;
  const adminUrl = new URL(url); adminUrl.pathname = '/postgres';
  const admin = postgres(adminUrl.toString(), { max: 1, onnotice: () => {} });
  await admin.unsafe(`DROP DATABASE IF EXISTS "${nombre}"`);
  await admin.unsafe(`CREATE DATABASE "${nombre}"`);
  const destUrl = new URL(url); destUrl.pathname = `/${nombre}`;
  const dest = postgres(destUrl.toString(), { max: 1, onnotice: () => {} });
  try {
    await dest.unsafe(await readFile(path.join(root, 'db', 'schema.sql'), 'utf8'));
    const result = await restoreInto(dest, leido);
    for (const r of result) assert.equal(r.restored, r.backup, `tabla ${r.table}`);
    // Mismo contenido, fila por fila
    for (const t of BACKUP_TABLES) {
      const q = `SELECT md5(coalesce(string_agg(row_to_json(x)::text, '|' ORDER BY x.id), '')) AS h FROM "${t}" x`;
      const [a] = await sql.unsafe(q);
      const [b] = await dest.unsafe(q);
      assert.equal(b.h, a.h, `contenido de ${t}`);
    }
    // Los consecutivos siguen después del último id: se puede crear una vivienda nueva
    const [v] = await dest`INSERT INTO vivienda (numero) VALUES ('9999') RETURNING id`;
    assert.ok(v.id > Math.max(0, ...backup.tables.vivienda.map((x) => x.id)));
  } finally {
    await dest.end();
    await admin.unsafe(`DROP DATABASE IF EXISTS "${nombre}"`);
    await admin.end();
  }
});

test('reportes: filtro por casa', async () => {
  const todas = await api('GET', '/reports/asignaciones');
  assert.equal(todas.status, 200);
  const una = todas.data.rows ? todas.data.rows[0] : todas.data[0];
  assert.ok(una, 'hay asignaciones para probar');
  const casa = String(una.house);
  const r = await api('GET', `/reports/asignaciones?house=${encodeURIComponent(casa)}`);
  assert.equal(r.status, 200);
  const filas = r.data.rows ?? r.data;
  assert.ok(filas.length >= 1);
  assert.ok(filas.every((x) => String(x.house) === casa));
  const mov = await api('GET', `/reports/movimientos?house=${encodeURIComponent(casa)}`);
  assert.equal(mov.status, 200);
});

test('alerta de exceso de tiempo: vehículo dentro sin asignación vigente y salida en la celda correcta', async () => {
  const { checkOverstays } = await import('../src/services/alerts.js');
  await checkOverstays(); // avisa los casos que ya existían en los datos de prueba
  // Un residente con asignación vigente entra al parqueadero
  const [a] = await sql`
    SELECT pa.id, pa.celda_id, v.placa FROM asignacion pa
    JOIN ciclo c ON c.id = pa.ciclo_id JOIN vehiculo v ON v.residente_id = pa.residente_id AND v.activo
    JOIN celda s ON s.id = pa.celda_id
    WHERE pa.estado = 'vigente' AND c.estado = 'activo' AND NOT s.ocupada
      AND NOT EXISTS (SELECT 1 FROM movimiento_vehiculo m WHERE m.placa = v.placa)
    LIMIT 1`;
  assert.ok(a, 'hay una asignación libre para probar');
  const e = await api('POST', '/movements', { plate: a.plate, type: 'entrada' }, 'guarda');
  assert.equal(e.status, 201);
  assert.equal(await checkOverstays(), 0, 'con la asignación vigente no hay exceso');
  // La asignación termina, pero el carro sigue adentro
  await sql`UPDATE asignacion SET estado = 'finalizada' WHERE id = ${a.id}`;
  try {
    assert.ok((await checkOverstays()) >= 1, 'detecta el exceso');
    const [n] = await sql`SELECT count(*)::int AS n FROM notificacion WHERE titulo LIKE ${'%' + a.plate + '%'}`;
    assert.ok(n.n >= 2, 'avisa a la administración y al guarda');
    assert.equal(await checkOverstays(), 0, 'no repite la misma alerta');
  } finally {
    await sql`UPDATE asignacion SET estado = 'vigente' WHERE id = ${a.id}`;
    await api('POST', '/movements', { plate: a.plate, type: 'salida' }, 'guarda');
  }

  // Al registrar la salida se libera la celda donde entró, aunque al residente ya le hayan cambiado la celda
  const libres = await sql`
    SELECT pa.id, pa.celda_id, v.placa FROM asignacion pa
    JOIN ciclo c ON c.id = pa.ciclo_id JOIN vehiculo v ON v.residente_id = pa.residente_id AND v.activo
    JOIN celda s ON s.id = pa.celda_id
    WHERE pa.estado = 'vigente' AND c.estado = 'activo' AND NOT s.ocupada
      AND NOT EXISTS (SELECT 1 FROM movimiento_vehiculo m WHERE m.placa = v.placa)
    ORDER BY pa.id LIMIT 2`;
  assert.equal(libres.length, 2, 'hay dos asignaciones libres para probar');
  const [c, d] = libres;
  assert.equal((await api('POST', '/movements', { plate: c.plate, type: 'entrada' }, 'guarda')).status, 201);
  // Con el carro adentro, al residente le cambian la celda por otra
  await sql`UPDATE asignacion SET estado = 'cancelada' WHERE id = ${d.id}`;
  await sql`UPDATE asignacion SET celda_id = ${d.parking_spot_id} WHERE id = ${c.id}`;
  try {
    assert.equal((await api('POST', '/movements', { plate: c.plate, type: 'salida' }, 'guarda')).status, 201);
    const [x] = await sql`SELECT ocupada FROM celda WHERE id = ${c.parking_spot_id}`;
    assert.equal(x.is_occupied, false, 'la celda donde estaba el carro queda libre');
  } finally {
    await sql`UPDATE asignacion SET celda_id = ${c.parking_spot_id} WHERE id = ${c.id}`;
    await sql`UPDATE asignacion SET estado = 'vigente' WHERE id = ${d.id}`;
    await sql`UPDATE celda SET ocupada = FALSE WHERE id IN (${c.parking_spot_id}, ${d.parking_spot_id})`;
  }
});
