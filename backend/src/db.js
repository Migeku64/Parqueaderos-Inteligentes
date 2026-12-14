import postgres from 'postgres';
import { config } from './config.js';
import { toApi, toDb } from './naming.js';

export const sql = postgres(config.databaseUrl, {
  max: 10,
  ssl: config.databaseSsl ? 'require' : false,
  onnotice: () => {},
  // Hora de Colombia para «hoy», los días de la semana y los filtros por fecha
  // (sin esto la base usa UTC y después de las 7:00 p. m. ya cuenta como el día siguiente)
  connection: { TimeZone: config.timezone },
  // La API usa sus propios nombres de campo; naming.js los relaciona con las columnas
  transform: { column: { from: toApi, to: toDb } },
  // Devuelve DATE como texto 'YYYY-MM-DD' (evita corrimientos de zona horaria)
  types: {
    date: {
      to: 1082,
      from: [1082],
      serialize: (x) => (x instanceof Date ? x.toISOString().slice(0, 10) : x),
      parse: (x) => x,
    },
  },
});

/** Convierte NUMERIC/BIGINT (que llegan como texto) a número. */
export function num(v) {
  return v === null || v === undefined ? v : Number(v);
}
