import { createServer } from './app.js';
import { config } from './config.js';
import { sql } from './db.js';
import { runDueBackup } from './services/backup.js';
import { notify } from './events.js';
import { fmtFecha } from './fechas.js';
import { runScheduledDraws } from './services/drawRunner.js';
import { runScheduledAuditReport } from './services/auditReport.js';
import { checkOverstays } from './services/alerts.js';

const server = createServer();

server.on('error', (err) => {
  if (err.code === 'EADDRINUSE') {
    console.error(`\nERROR: el puerto ${config.port} ya está ocupado por otro programa (probablemente otra ventana de la API).`);
    console.error('Cierre las otras ventanas de INICIAR.bat, o ejecute en PowerShell:');
    console.error(`   netstat -ano | findstr :${config.port}     (y luego)  taskkill /PID <numero> /F\n`);
  } else {
    console.error('ERROR al iniciar el servidor:', err.message);
  }
  process.exit(1);
});

server.listen(config.port, '0.0.0.0', () => {
  console.log(`API de parqueaderos escuchando en http://0.0.0.0:${config.port}`);
  console.log(`WebSocket en ws://0.0.0.0:${config.port}/ws?token=<JWT>`);
});

// ---- Tareas programadas ----
const HOUR = 3600_000;

// Respaldo automático (RF20)
// Se revisa al arrancar y cada 15 minutos si ya pasó el intervalo desde el último respaldo
// (un temporizador de 24 h no sirve en Render gratuito, que apaga el servidor sin uso).
async function dueBackup() {
  try {
    await runDueBackup();
  } catch (err) {
    console.error('[backup] revisión programada', err);
  }
}
setTimeout(dueBackup, 20_000).unref();
setInterval(dueBackup, 15 * 60_000).unref();

// Recordatorio de fin de ciclo: 7 días antes, una sola vez por ciclo (RF13)
async function cycleReminders() {
  try {
    const cycles = await sql`
      SELECT c.* FROM ciclo c
      WHERE c.estado = 'activo' AND c.fecha_fin - (now() AT TIME ZONE ${config.timezone})::date BETWEEN 0 AND 7
        AND NOT EXISTS (SELECT 1 FROM notificacion n WHERE n.categoria = 'fin_ciclo_' || c.id)`;
    for (const c of cycles) {
      const rows = await sql`SELECT residente_id FROM asignacion WHERE ciclo_id = ${c.id} AND estado = 'vigente'`;
      await notify({
        residentIds: rows.map((x) => x.resident_id),
        title: 'Su ciclo de parqueadero está por terminar',
        body: `El ciclo "${c.name}" finaliza el ${fmtFecha(c.end_date)}.`,
        kind: `fin_ciclo_${c.id}`,
      });
      await notify({
        role: 'admin',
        title: `El ciclo "${c.name}" termina pronto`,
        body: `Finaliza el ${fmtFecha(c.end_date)}. Recuerde programar el próximo sorteo.`,
        kind: `fin_ciclo_${c.id}`,
      });
    }
  } catch (err) {
    console.error('[recordatorios]', err.message);
  }
}
setTimeout(cycleReminders, 10_000).unref();
setInterval(cycleReminders, 6 * HOUR).unref();

// Sorteo automático en la fecha y hora programadas (se revisa al iniciar y cada minuto,
// para que caiga a la hora exacta; si una revisión sigue en curso, la siguiente espera)
let drawsRunning = false;
async function scheduledDraws() {
  if (drawsRunning) return;
  drawsRunning = true;
  try {
    await runScheduledDraws();
  } catch (err) {
    console.error('[sorteo automático]', err.message);
  } finally {
    drawsRunning = false;
  }
}
setTimeout(scheduledDraws, 15_000).unref();
setInterval(scheduledDraws, 60_000).unref();

// Informe semanal de auditoría para la administración (se revisa al iniciar y cada hora)
async function auditReport() {
  try {
    await runScheduledAuditReport();
  } catch (err) {
    console.error('[informe de auditoría]', err.message);
  }
}
setTimeout(auditReport, 30_000).unref();
setInterval(auditReport, HOUR).unref();

async function shutdown() {
  console.log('Cerrando servidor...');
  server.close();
  await sql.end({ timeout: 5 });
  process.exit(0);
}
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);

// Exceso de tiempo de uso (HU-003): vehículos que siguen en una celda cuando su asignación ya terminó
async function overstays() {
  try {
    const n = await checkOverstays();
    if (n) console.log(`[exceso de tiempo] ${n} vehículo(s) siguen en una celda sin asignación vigente`);
  } catch (err) {
    console.error('[exceso de tiempo]', err.message);
  }
}
setTimeout(overstays, 45_000).unref();
setInterval(overstays, HOUR).unref();
