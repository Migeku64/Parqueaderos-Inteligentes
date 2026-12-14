// Fechas y horas para los textos que lee la gente (notificaciones y correos), en formato de Colombia.

/** '2026-12-13' -> '13/12/2026' */
export function fmtFecha(value) {
  const s = String(value ?? '').slice(0, 10);
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s);
  return m ? `${m[3]}/${m[2]}/${m[1]}` : s;
}

/** '18:40' o '18:40:00' -> '6:40 p. m.' */
export function fmtHora(value) {
  const [h, min] = String(value).split(':').map(Number);
  const h12 = h % 12 === 0 ? 12 : h % 12;
  return `${h12}:${String(min).padStart(2, '0')} ${h < 12 ? 'a. m.' : 'p. m.'}`;
}

/** Fecha del sorteo con la hora si es automático: '13/12/2026 a las 6:40 p. m.' */
export function fmtSorteo(date, time) {
  return time ? `${fmtFecha(date)} a las ${fmtHora(time)}` : fmtFecha(date);
}

/** Cierra la frase con punto sin repetirlo ('… p. m.' no queda '… p. m..') */
export function conPunto(text) {
  return String(text).endsWith('.') ? String(text) : `${text}.`;
}
