// Vista del residente, notificaciones (RF13), auditoría (RF15) y respaldos (RF20).
import { createReadStream } from 'node:fs';
import { stat } from 'node:fs/promises';
import { sql } from '../db.js';
import { config } from '../config.js';
import { badRequest, notFound, intParam, toCsv } from '../http.js';
import { ADMIN, ANY, requireRole } from '../auth.js';
import { audit } from '../events.js';
import { runBackup, backupPath, backupContent, backupToXlsx } from '../services/backup.js';
import { toPdf, toXlsx } from '../services/export.js';
import { auditSummary, sendAuditReport } from '../services/auditReport.js';
import { evaluateResidents } from '../services/draw.js';
import { getResident } from './residents.js';
import { emailEnabled, emailConfig } from '../services/email.js';
import { fmtFecha } from '../fechas.js';
import { findOverstays } from '../services/alerts.js';

const RESIDENT = requireRole('residente');

export default function miscRoutes(r) {
  // ---------- Resumen para el residente (pantallas "Residente" y "Sorteos" del mockup) ----------
  r.get('/me/summary', RESIDENT, async (ctx) => {
    const res = await getResident(ctx.user.resident_id);
    if (!res) throw notFound('Residente no encontrado');
    const [active] = await sql`SELECT * FROM ciclo WHERE estado = 'activo'`;
    const [next] = await sql`SELECT * FROM ciclo WHERE estado = 'planeado' ORDER BY fecha_inicio LIMIT 1`;
    const history = await sql`
      SELECT c.nombre AS cycle_name, c.fecha_inicio, c.fecha_fin, s.codigo AS spot_code, pa.estado, pa.metodo, pa.puntaje_ipa
      FROM asignacion pa JOIN ciclo c ON c.id = pa.ciclo_id JOIN celda s ON s.id = pa.celda_id
      WHERE pa.residente_id = ${res.id} ORDER BY c.fecha_inicio DESC LIMIT 20`;
    const [nextAssignment] = next
      ? await sql`SELECT s.codigo AS spot_code FROM asignacion pa JOIN celda s ON s.id = pa.celda_id
                  WHERE pa.ciclo_id = ${next.id} AND pa.residente_id = ${res.id} AND pa.estado = 'vigente'`
      : [];

    // Prioridad estimada para el próximo sorteo
    let priority = null;
    if (next) {
      const { eligible, excluded } = await evaluateResidents(next);
      const mine = eligible.find((e) => e.resident_id === res.id);
      const ex = excluded.find((e) => e.resident_id === res.id);
      priority = mine
        ? { eligible: true, ipa: mine.ipa, components: mine.components, position: eligible.indexOf(mine) + 1, of: eligible.length }
        : { eligible: false, reasons: ex ? ex.reasons : [], ipa: ex?.ipa, components: ex?.components };
    }

    const current = res.current_assignment;
    return {
      resident: {
        id: res.id,
        full_name: res.full_name,
        house: res.house,
        resident_type: res.resident_type,
        document_number: res.document_number,
        phone: res.phone,
        email: res.email,
        status: res.status,
        debt: Number(res.debt),
      },
      vehicles: res.vehicles,
      turn_status: current ? 'ACTIVO' : nextAssignment ? 'PRÓXIMO' : 'INACTIVO',
      current_assignment: current,
      next_assignment: nextAssignment ? { ...nextAssignment, cycle_name: next.name, start_date: next.start_date } : null,
      active_cycle: active || null,
      next_cycle: next || null,
      next_draw_date: next?.draw_date || null,
      next_draw_time: next?.draw_date ? String(next.draw_time ?? '08:00').slice(0, 5) : null,
      next_draw_auto: Boolean(next?.auto_draw),
      priority,
      history,
    };
  });

  // ---------- Notificaciones ----------
  r.get('/notifications', ANY, async (ctx) => {
    const items = await sql`
      SELECT id, titulo, cuerpo, categoria, creado_en, leido_en FROM notificacion
      WHERE cuenta_usuario_id = ${ctx.user.id} ORDER BY creado_en DESC, id DESC LIMIT 100`;
    const [{ unread }] = await sql`
      SELECT count(*)::int AS unread FROM notificacion WHERE cuenta_usuario_id = ${ctx.user.id} AND leido_en IS NULL`;
    return { unread, items };
  });

  r.post('/notifications/:id/read', ANY, async (ctx) => {
    await sql`UPDATE notificacion SET leido_en = now()
              WHERE id = ${intParam(ctx.params.id)} AND cuenta_usuario_id = ${ctx.user.id} AND leido_en IS NULL`;
    return { ok: true };
  });

  r.post('/notifications/read-all', ANY, async (ctx) => {
    await sql`UPDATE notificacion SET leido_en = now() WHERE cuenta_usuario_id = ${ctx.user.id} AND leido_en IS NULL`;
    return { ok: true };
  });

  // Borrar notificaciones: cada usuario solo borra las suyas. Las alertas de seguridad
  // siguen registradas en la auditoría aunque se borre el aviso.
  r.delete('/notifications/:id', ANY, async (ctx) => {
    const rows = await sql`DELETE FROM notificacion
      WHERE id = ${intParam(ctx.params.id)} AND cuenta_usuario_id = ${ctx.user.id} RETURNING id`;
    if (!rows.length) throw notFound('Notificación no encontrada');
    return { deleted: 1 };
  });

  // ?only=read borra solo las leídas; sin parámetro, todas
  r.delete('/notifications', ANY, async (ctx) => {
    const onlyRead = ctx.query.only === 'read';
    const rows = onlyRead
      ? await sql`DELETE FROM notificacion WHERE cuenta_usuario_id = ${ctx.user.id} AND leido_en IS NOT NULL RETURNING id`
      : await sql`DELETE FROM notificacion WHERE cuenta_usuario_id = ${ctx.user.id} RETURNING id`;
    return { deleted: rows.length };
  });

  // ---------- Auditoría ----------
  const auditQuery = (q, limit) => sql`
      SELECT a.id, a.accion, a.entidad, a.entidad_id, a.realizado_en, a.detalles, u.usuario
      FROM auditoria a LEFT JOIN cuenta_usuario u ON u.id = a.cuenta_usuario_id
      WHERE (${q.action || null}::text IS NULL OR a.accion = ${q.action || null})
        AND (${q.from || null}::date IS NULL OR a.realizado_en >= ${q.from || null}::date::timestamp AT TIME ZONE ${config.timezone})
        AND (${q.to || null}::date IS NULL OR a.realizado_en < (${q.to || null}::date + 1)::timestamp AT TIME ZONE ${config.timezone})
      ORDER BY a.realizado_en DESC, a.id DESC LIMIT ${limit}`;

  // Lista de la auditoría; con ?format=pdf|xlsx|csv se descarga el archivo (RF15, RF19)
  r.get('/audit', ADMIN, async (ctx) => {
    const q = ctx.query;
    if (!q.format) return auditQuery(q, Math.min(Number(q.limit) || 200, 1000));
    const columns = [
      { key: 'performed_at', label: 'Fecha y hora' },
      { key: 'username', label: 'Usuario' },
      { key: 'action', label: 'Acción' },
      { key: 'entity', label: 'Entidad' },
      { key: 'detail', label: 'Detalle' },
    ];
    const rows = (await auditQuery(q, 5000)).map((a) => ({
      performed_at: a.performed_at,
      username: a.username || 'sistema',
      action: a.action,
      entity: [a.entity_name, a.entity_id].filter((v) => v !== null && v !== undefined).join(' '),
      detail: a.details ? JSON.stringify(a.details).slice(0, 200) : '',
    }));
    const title = 'Registro de auditoría';
    const filters = { from: q.from || null, to: q.to || null };
    const exporters = {
      csv: () => [toCsv(rows, columns), 'text/csv; charset=utf-8'],
      pdf: () => [toPdf({ title, columns, rows, filters }), 'application/pdf'],
      xlsx: () => [toXlsx({ title, columns, rows, filters }), 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'],
    };
    const make = exporters[q.format];
    if (!make) throw badRequest('Formato inválido (use pdf, xlsx o csv)');
    const [body, type] = make();
    await audit(null, ctx.user.id, 'exportar_auditoria', null, null, { formato: q.format, registros: rows.length });
    const name = `auditoria-${new Date().toISOString().slice(0, 10)}.${q.format}`;
    ctx.send(200, body, type, { 'Content-Disposition': `attachment; filename="${name}"` });
  });

  // Resumen de la actividad (el mismo del informe semanal)
  r.get('/audit/summary', ADMIN, async (ctx) => auditSummary(Math.min(Math.max(Number(ctx.query.days) || 7, 1), 90)));

  // Enviar el informe de auditoría ahora (además del envío automático semanal)
  r.post('/audit/report', ADMIN, async (ctx) =>
    sendAuditReport({ userId: ctx.user.id, days: Math.min(Math.max(Number(ctx.body.days) || 7, 1), 90) }),
  );

  // ---------- Lista de revisión ----------
  // Revisa en un solo paso que todo esté listo para operar: servidor, celdas, residentes,
  // ciclo, sorteo, guardas, respaldo y correo. Cada punto: ok (listo), revisar o falta.
  r.get('/checklist', ADMIN, async () => {
    const t0 = Date.now();
    await sql`SELECT 1`;
    const dbMs = Date.now() - t0;
    const [c] = await sql`
      SELECT (SELECT count(*)::int FROM celda WHERE activo) AS spots,
             (SELECT count(*)::int FROM celda WHERE activo AND para_discapacidad) AS disabled_spots,
             (SELECT count(*)::int FROM residente WHERE estado = 'activo') AS residents,
             (SELECT count(*)::int FROM cuenta_usuario WHERE rol = 'guarda' AND activo AND NOT bloqueado) AS guards`;
    const [active] = await sql`
      SELECT c.nombre, c.fecha_fin,
             c.fecha_fin - (now() AT TIME ZONE ${config.timezone})::date AS days_left,
             (SELECT count(*)::int FROM asignacion a WHERE a.ciclo_id = c.id AND a.estado = 'vigente') AS assigned,
             (SELECT count(*)::int FROM asignacion a JOIN residente r ON r.id = a.residente_id
               WHERE a.ciclo_id = c.id AND a.estado = 'vigente' AND r.deuda > 0) AS with_debt
      FROM ciclo c WHERE c.estado = 'activo'`;
    const [next] = await sql`SELECT nombre, fecha_inicio FROM ciclo WHERE estado = 'planeado' ORDER BY fecha_inicio LIMIT 1`;
    const [backup] = await sql`
      SELECT estado, error, creado_en, extract(epoch FROM now() - creado_en)::int AS seconds_ago
      FROM respaldo ORDER BY creado_en DESC LIMIT 1`;

    const items = [];
    const add = (id, title, status, detail, section = null) => items.push({ id, title, status, detail, section });

    add('servidor', 'Servidor y base de datos', 'ok', `Responden bien (base de datos en ${dbMs} ms).`);

    if (c.spots > 0) {
      add('celdas', 'Celdas', 'ok',
        `${c.spots} celdas activas${c.disabled_spots ? `, ${c.disabled_spots} para personas con discapacidad` : ''}.`);
    } else {
      add('celdas', 'Celdas', 'falta', 'No hay celdas activas. Créelas en el mapa.', 'Mapa');
    }

    if (c.residents > 0) add('residentes', 'Residentes', 'ok', `${c.residents} residentes activos.`);
    else add('residentes', 'Residentes', 'falta', 'No hay residentes. Regístrelos o cárguelos desde Excel.', 'Residentes');

    if (active) {
      const days = Number(active.days_left);
      if (days <= 7) {
        add('ciclo', 'Ciclo activo', 'revisar',
          `${active.name} termina el ${fmtFecha(active.end_date)} (${days <= 0 ? 'hoy' : `en ${days} días`}). Prepare el siguiente ciclo.`,
          'Ciclos y sorteos');
      } else {
        add('ciclo', 'Ciclo activo', 'ok', `${active.name}, hasta el ${fmtFecha(active.end_date)} (quedan ${days} días).`);
      }
      if (active.assigned > 0) add('sorteo', 'Sorteo y asignaciones', 'ok', `${active.assigned} celdas asignadas en el ciclo.`);
      else add('sorteo', 'Sorteo y asignaciones', 'falta', 'El ciclo activo no tiene celdas asignadas. Haga el sorteo.', 'Ciclos y sorteos');
    } else if (next) {
      add('ciclo', 'Ciclo activo', 'revisar',
        `No hay ciclo activo. El próximo es ${next.name} y empieza el ${fmtFecha(next.start_date)}.`, 'Ciclos y sorteos');
      add('sorteo', 'Sorteo y asignaciones', 'revisar', 'Sin ciclo activo todavía no hay asignaciones.', 'Ciclos y sorteos');
    } else {
      add('ciclo', 'Ciclo activo', 'falta', 'No hay ningún ciclo. Cree uno con sus fechas.', 'Ciclos y sorteos');
      add('sorteo', 'Sorteo y asignaciones', 'falta', 'Sin ciclo no se puede hacer el sorteo.', 'Ciclos y sorteos');
    }

    if (c.guards > 0) add('guardas', 'Cuentas de guarda', 'ok', `${c.guards} ${c.guards === 1 ? 'cuenta activa' : 'cuentas activas'} para la portería.`);
    else add('guardas', 'Cuentas de guarda', 'falta', 'No hay cuentas de guarda activas. Cree una en Usuarios.', 'Usuarios');

    const overstays = await findOverstays();
    if (overstays.length) {
      const placas = overstays.slice(0, 3).map((x) => `${x.plate} (${x.spot_code})`).join(', ');
      add('exceso', 'Vehículos con tiempo excedido', 'revisar',
        `${overstays.length} ${overstays.length === 1 ? 'vehículo sigue' : 'vehículos siguen'} en una celda sin asignación vigente: ${placas}${overstays.length > 3 ? '…' : ''}.`,
        'Mapa');
    } else {
      add('exceso', 'Vehículos con tiempo excedido', 'ok', 'Ningún vehículo está en una celda sin asignación vigente.');
    }

    if (active && active.with_debt > 0) {
      add('deudas', 'Residentes con celda y deuda', 'revisar',
        `${active.with_debt} ${active.with_debt === 1 ? 'residente con celda tiene' : 'residentes con celda tienen'} deuda.`, 'Residentes');
    } else {
      add('deudas', 'Residentes con celda y deuda', 'ok', 'Ningún residente con celda tiene deuda.');
    }

    const limit = (config.backupIntervalHours + 2) * 3600;
    if (!backup) {
      add('respaldo', 'Respaldo', 'falta', 'Todavía no hay respaldos. Haga uno ahora.', 'Auditoría y respaldos');
    } else if (backup.status !== 'ok') {
      add('respaldo', 'Respaldo', 'revisar', `El último respaldo falló: ${backup.error || 'sin detalle'}.`, 'Auditoría y respaldos');
    } else {
      const h = Math.floor(backup.seconds_ago / 3600);
      const ago = h < 1 ? 'hace menos de una hora' : h === 1 ? 'hace 1 hora' : h < 48 ? `hace ${h} horas` : `hace ${Math.floor(h / 24)} días`;
      if (backup.seconds_ago <= limit) add('respaldo', 'Respaldo', 'ok', `El último respaldo salió bien ${ago}.`);
      else add('respaldo', 'Respaldo', 'revisar', `El último respaldo es de ${ago}. Haga uno ahora.`, 'Auditoría y respaldos');
    }

    if (emailEnabled() && emailConfig().admins.length) add('correo', 'Correo', 'ok', 'Los avisos y respaldos se envían por correo.');
    else add('correo', 'Correo', 'revisar', 'El correo no está configurado: los avisos solo llegan dentro de la app.');

    return {
      items,
      ok: items.filter((i) => i.status === 'ok').length,
      revisar: items.filter((i) => i.status === 'revisar').length,
      falta: items.filter((i) => i.status === 'falta').length,
    };
  });

  // ---------- Respaldos ----------
  r.get('/backups', ADMIN, async () => sql`
    SELECT id, nombre_archivo, tamano_bytes, estado, error, disparador, creado_en, enviado_correo_en,
           contenido IS NOT NULL AS en_la_nube
    FROM respaldo ORDER BY creado_en DESC LIMIT 100`);

  r.post('/backups', ADMIN, async (ctx) => {
    const rec = await runBackup('manual');
    await audit(null, ctx.user.id, 'respaldo_manual', 'respaldo', rec.id, { archivo: rec.file_name, estado: rec.status });
    ctx.status = 201;
    return rec;
  });

  r.get('/backups/:id/download', ADMIN, async (ctx) => {
    const id = intParam(ctx.params.id);
    const [rec] = await sql`SELECT id, nombre_archivo FROM respaldo WHERE id = ${id} AND estado = 'ok'`;
    if (!rec) throw notFound('Respaldo no encontrado');
    // Primero la copia guardada en la base de datos (no depende del disco del servidor)
    const content = await backupContent(id);
    // ?format=xlsx: el mismo respaldo en Excel, una hoja por tabla, para leerlo
    if (content && ctx.query?.format === 'xlsx') {
      const xlsx = backupToXlsx(content);
      ctx.sent = true;
      ctx.res.writeHead(200, {
        'Content-Type': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'Content-Length': xlsx.length,
        'Content-Disposition': `attachment; filename="${rec.file_name.replace(/\.json$/, '.xlsx')}"`,
      });
      ctx.res.end(xlsx);
      return;
    }
    if (content) {
      ctx.sent = true;
      ctx.res.writeHead(200, {
        // Se envía como archivo (no como respuesta JSON de la API) para que la app lo guarde tal cual
        'Content-Type': 'application/octet-stream',
        'Content-Length': content.length,
        'Content-Disposition': `attachment; filename="${rec.file_name}"`,
      });
      ctx.res.end(content);
      return;
    }
    const file = backupPath(rec.file_name);
    if (!file) throw notFound('Respaldo no encontrado');
    try {
      const { size } = await stat(file);
      ctx.sent = true;
      ctx.res.writeHead(200, {
        'Content-Type': 'application/octet-stream',
        'Content-Length': size,
        'Content-Disposition': `attachment; filename="${rec.file_name}"`,
      });
      createReadStream(file).pipe(ctx.res);
    } catch {
      throw notFound('El archivo del respaldo ya no existe');
    }
  });
}
