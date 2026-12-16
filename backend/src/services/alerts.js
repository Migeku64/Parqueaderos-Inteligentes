// Alertas automáticas de actividad sospechosa (complementan la auditoría del RF15).
// Cada alerta se notifica a la administración (en la aplicación y por correo) y queda en la auditoría.
import { sql } from '../db.js';
import { config } from '../config.js';
import { audit, notify } from '../events.js';

/** Hora local (0-23) en la zona horaria del conjunto. */
export function localHour(date = new Date()) {
  const h = new Intl.DateTimeFormat('en-US', { timeZone: config.timezone, hour: 'numeric', hourCycle: 'h23' }).format(date);
  return Number(h) % 24;
}

/** ¿La hora está dentro del horario nocturno configurado (por defecto de 10:00 p. m. a 5:00 a. m.)? */
export function isNightHour(date = new Date()) {
  const h = localHour(date);
  const { nightStart, nightEnd } = config.alerts;
  return nightStart > nightEnd ? h >= nightStart || h < nightEnd : h >= nightStart && h < nightEnd;
}

async function raise({ userId = null, type, title, body, entity = null, entityId = null, details = {} }) {
  await notify({ role: 'admin', title: `Alerta de seguridad: ${title}`, body, kind: 'alerta' });
  await audit(null, userId, 'alerta_seguridad', entity, entityId, { tipo: type, ...details });
}

/** Varios ingresos rechazados de la misma placa en poco tiempo (posible intento de ingreso indebido). */
export async function checkRejectedPlate(plate) {
  const { rejectedCount, rejectedMinutes } = config.alerts;
  const [{ n }] = await sql`
    SELECT count(*)::int AS n FROM movimiento_vehiculo
    WHERE placa = ${plate} AND NOT autorizado
      AND registrado_en >= now() - make_interval(mins => ${rejectedMinutes})`;
  // Se avisa una sola vez, justo cuando se alcanza el límite
  if (n !== rejectedCount) return false;
  await raise({
    type: 'ingresos_rechazados',
    title: `ingresos rechazados de la placa ${plate}`,
    body: `La placa ${plate} tuvo ${n} intentos de ingreso rechazados en los últimos ${rejectedMinutes} minutos. Verifique con el guarda de seguridad.`,
    entity: 'movimiento_vehiculo',
    details: { placa: plate, rechazos: n, minutos: rejectedMinutes },
  });
  return true;
}

/** Varias eliminaciones seguidas hechas por el mismo usuario. */
export async function checkMassDeletion(userId) {
  if (!userId) return false;
  const { deletionCount, deletionMinutes } = config.alerts;
  const [{ n }] = await sql`
    SELECT count(*)::int AS n FROM auditoria
    WHERE cuenta_usuario_id = ${userId} AND accion LIKE 'eliminar%'
      AND realizado_en >= now() - make_interval(mins => ${deletionMinutes})`;
  if (n !== deletionCount) return false;
  const [u] = await sql`SELECT usuario FROM cuenta_usuario WHERE id = ${userId}`;
  await raise({
    userId,
    type: 'eliminaciones_seguidas',
    title: `${n} eliminaciones seguidas`,
    body: `El usuario ${u?.username ?? userId} eliminó ${n} registros en menos de ${deletionMinutes} minutos. Revise la auditoría.`,
    entity: 'cuenta_usuario',
    entityId: userId,
    details: { eliminaciones: n, minutos: deletionMinutes },
  });
  return true;
}

/** Inicio de sesión de un administrador en horario nocturno. */
export async function checkNightAdminLogin(user, date = new Date()) {
  if (user.role !== 'admin' || !isNightHour(date)) return false;
  await raise({
    userId: user.id,
    type: 'ingreso_nocturno',
    title: `ingreso de ${user.username} en horario nocturno`,
    body: `El administrador ${user.username} inició sesión a las ${String(localHour(date)).padStart(2, '0')}:00 (hora de Colombia). Si no fue usted, cambie la contraseña y bloquee la cuenta.`,
    entity: 'cuenta_usuario',
    entityId: user.id,
    details: { usuario: user.username },
  });
  return true;
}

/**
 * Exceso de tiempo de uso (HU-003): un vehículo sigue dentro de una celda cuando su asignación
 * ya no está vigente (el ciclo terminó o la asignación se canceló).
 * Con onlyNew devuelve solo los que aún no tienen alerta.
 */
export async function findOverstays({ onlyNew = false } = {}) {
  return sql`
    SELECT s.id AS spot_id, s.codigo AS spot_code, m.id AS mov_id, m.placa, m.registrado_en,
           r.nombre_completo, CASE WHEN h.bloque = '' THEN h.numero ELSE h.bloque || '-' || h.numero END AS house
    FROM celda s
    JOIN LATERAL (SELECT * FROM movimiento_vehiculo mv
                  WHERE mv.celda_id = s.id AND mv.tipo = 'entrada' AND mv.autorizado
                  ORDER BY mv.registrado_en DESC, mv.id DESC LIMIT 1) m ON TRUE
    LEFT JOIN vehiculo v ON v.id = m.vehiculo_id
    LEFT JOIN residente r ON r.id = v.residente_id
    LEFT JOIN vivienda h ON h.id = r.vivienda_id
    WHERE s.ocupada
      AND NOT EXISTS (SELECT 1 FROM movimiento_vehiculo sal
                      WHERE sal.placa = m.placa AND sal.tipo = 'salida' AND sal.autorizado
                        AND (sal.registrado_en, sal.id) > (m.registrado_en, m.id))
      AND NOT EXISTS (SELECT 1 FROM asignacion a JOIN ciclo c ON c.id = a.ciclo_id
                      WHERE a.celda_id = s.id AND a.residente_id = r.id
                        AND a.estado = 'vigente' AND c.estado = 'activo')
      AND (NOT ${onlyNew} OR NOT EXISTS (SELECT 1 FROM auditoria au
                      WHERE au.accion = 'alerta_seguridad' AND au.entidad = 'movimiento_vehiculo'
                        AND au.entidad_id = m.id AND au.detalles->>'tipo' = 'exceso_tiempo'))
    ORDER BY s.codigo`;
}

/**
 * Exceso de tiempo de uso (HU-003): avisa a la administración y al guarda una sola vez por cada entrada
 * y lo deja en la auditoría. Devuelve cuántos casos nuevos encontró.
 */
export async function checkOverstays() {
  const rows = await findOverstays({ onlyNew: true });
  for (const x of rows) {
    const quien = x.full_name ? `${x.full_name} (casa ${x.house})` : 'un residente';
    const body = `El vehículo ${x.plate} de ${quien} sigue en la celda ${x.spot_code}, pero su asignación ya terminó. ` +
      'Solicite la salida del vehículo para liberar la celda.';
    await raise({
      type: 'exceso_tiempo',
      title: `vehículo ${x.plate} excedió el tiempo de uso`,
      body,
      entity: 'movimiento_vehiculo',
      entityId: x.mov_id,
      details: { placa: x.plate, celda: x.spot_code },
    });
    await notify({ role: 'guarda', title: `Exceso de tiempo: ${x.plate} en la celda ${x.spot_code}`, body, kind: 'alerta' });
  }
  return rows.length;
}

/** Ejecuta una verificación sin interrumpir la operación principal si algo falla. */
export function runCheck(promise) {
  return promise.catch((err) => console.error('[alertas]', err.message));
}
