// Restaura un respaldo (el .json o el .zip que llega al correo) en una base de datos de PRUEBA.
//
// Uso (PowerShell, desde la carpeta backend):
//   $env:RESTORE_DATABASE_URL = "<cadena de conexión de la rama de prueba de Neon>"
//   node scripts/restaurar.js "C:\ruta\respaldo-....zip" --confirmar
//
// Seguridad:
//   - Usa su propia variable (RESTORE_DATABASE_URL), nunca la DATABASE_URL de backend/.env.
//   - Se niega a correr si la base de destino es la misma de backend/.env.
//   - Sin --confirmar solo muestra qué haría, sin tocar nada.
//   - Todo ocurre en una sola transacción: si algo falla, la base queda como estaba.
// Al final compara cuántas filas tiene cada tabla contra el respaldo.
import { readFile } from 'node:fs/promises';
import { inflateRawSync } from 'node:zlib';
import postgres from 'postgres';
import { config } from '../src/config.js';
import { BACKUP_TABLES } from '../src/services/backup.js';

/** Lee el respaldo: acepta el .json o el .zip del correo (un solo archivo adentro). */
export function readBackupBuffer(buf, name = '') {
  if (buf.readUInt32LE(0) === 0x04034b50) {
    const method = buf.readUInt16LE(8);
    const compSize = buf.readUInt32LE(18);
    const nameLen = buf.readUInt16LE(26);
    const extraLen = buf.readUInt16LE(28);
    const start = 30 + nameLen + extraLen;
    const data = buf.subarray(start, start + compSize);
    const raw = method === 8 ? inflateRawSync(data) : data;
    return JSON.parse(raw.toString('utf8'));
  }
  if (name && !name.toLowerCase().endsWith('.json')) throw new Error('El archivo debe ser el .json o el .zip del respaldo');
  return JSON.parse(buf.toString('utf8'));
}

/** Host y base de una cadena de conexión, para mostrarlos sin la contraseña. */
export function describeUrl(u) {
  const url = new URL(u);
  return `${url.hostname}/${decodeURIComponent(url.pathname.replace(/^\//, ''))}`;
}

/** Borra los datos de la base de destino y carga los del respaldo. Devuelve el conteo por tabla. */
export async function restoreInto(db, backup) {
  const tables = backup.tables || {};
  for (const t of BACKUP_TABLES) if (!Array.isArray(tables[t])) throw new Error(`El respaldo no trae la tabla ${t}`);
  const result = [];
  await db.begin(async (tx) => {
    await tx.unsafe(`TRUNCATE ${BACKUP_TABLES.map((t) => `"${t}"`).join(', ')} RESTART IDENTITY CASCADE`);
    for (const t of BACKUP_TABLES) {
      const rows = tables[t];
      if (rows.length) {
        // Solo las columnas que existen en la tabla y vienen en el respaldo (las demás toman su valor por defecto)
        const cols = (await tx`SELECT column_name FROM information_schema.columns
                               WHERE table_schema = 'public' AND table_name = ${t}`).map((c) => c.column_name);
        const keys = cols.filter((c) => Object.prototype.hasOwnProperty.call(rows[0], c));
        const list = keys.map((k) => `"${k}"`).join(', ');
        await tx.unsafe(
          `INSERT INTO "${t}" (${list}) SELECT ${list} FROM json_populate_recordset(NULL::"${t}", $1::text::json)`,
          [JSON.stringify(rows)],
        );
      }
      // Los consecutivos siguen después del último id restaurado
      await tx.unsafe(`SELECT setval(pg_get_serial_sequence('"${t}"', 'id'), COALESCE(MAX(id), 1), MAX(id) IS NOT NULL) FROM "${t}"`);
      const [{ n }] = await tx.unsafe(`SELECT count(*)::int AS n FROM "${t}"`);
      result.push({ table: t, backup: rows.length, restored: n });
    }
  });
  return result;
}

async function main() {
  const file = process.argv.slice(2).find((a) => !a.startsWith('--'));
  const confirm = process.argv.includes('--confirmar');
  const target = process.env.RESTORE_DATABASE_URL;
  if (!file) throw new Error('Indique el archivo del respaldo: node scripts/restaurar.js "respaldo.zip" --confirmar');
  if (!target) throw new Error('Defina RESTORE_DATABASE_URL con la cadena de conexión de la base de PRUEBA');
  if (config.databaseUrl && describeUrl(target) === describeUrl(config.databaseUrl)) {
    throw new Error('La base de destino es la misma de backend/.env. Por seguridad no se restaura ahí: use una rama de prueba.');
  }
  const backup = readBackupBuffer(await readFile(file), file);
  console.log(`Respaldo del ${backup.generated_at}`);
  for (const t of BACKUP_TABLES) console.log(`  ${t.padEnd(22)} ${String(backup.tables[t]?.length ?? 0).padStart(6)} filas`);
  console.log(`Destino: ${describeUrl(target)}`);
  if (!confirm) {
    console.log('\nNo se cambió nada. Para restaurar de verdad, repita el comando con --confirmar.');
    return;
  }
  // La cadena que copia Neon trae opciones (sslmode, channel_binding) que se manejan aquí
  const url = new URL(target);
  const mode = url.searchParams.get('sslmode');
  const ssl = (mode && mode !== 'disable') || /neon\.tech|render\.com|supabase/.test(url.hostname) ? 'require' : false;
  url.searchParams.delete('sslmode');
  url.searchParams.delete('channel_binding');
  const db = postgres(url.toString(), { max: 1, ssl, onnotice: () => {} });
  try {
    const result = await restoreInto(db, backup);
    console.log('\nTabla                   Respaldo  Restaurado');
    let ok = true;
    for (const r of result) {
      const same = r.backup === r.restored;
      ok &&= same;
      console.log(`${r.table.padEnd(22)} ${String(r.backup).padStart(9)} ${String(r.restored).padStart(11)}  ${same ? 'OK' : 'DIFERENTE'}`);
    }
    console.log(ok ? '\nRESTAURACIÓN CORRECTA: todas las tablas coinciden con el respaldo.' : '\nHay tablas que no coinciden.');
    if (!ok) process.exitCode = 1;
  } finally {
    await db.end();
  }
}

if (process.argv[1]?.endsWith('restaurar.js')) {
  main().catch((err) => {
    console.error('Error:', err.message || err);
    process.exit(1);
  });
}
