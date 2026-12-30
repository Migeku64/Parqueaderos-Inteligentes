// Límite de uso por equipo (dirección IP) para los servicios públicos, los que no piden sesión:
// inicio de sesión y «¿Olvidó su contraseña?». Evita que alguien pruebe contraseñas sin parar
// o llene de avisos a la administración. Se guarda en memoria: al reiniciar el servidor empieza de cero.

const buckets = new Map();

/** Dirección IP del equipo que hace la petición (en Render llega en X-Forwarded-For). */
export function clientIp(req) {
  const fwd = req?.headers?.['x-forwarded-for'];
  const ip = fwd ? String(fwd).split(',')[0] : req?.socket?.remoteAddress;
  return (ip || 'desconocida').trim();
}

function recent(key, windowMs, now) {
  const list = (buckets.get(key) || []).filter((t) => now - t < windowMs);
  if (list.length) buckets.set(key, list);
  else buckets.delete(key);
  return list;
}

/** true si ya se llegó al máximo de intentos en la ventana de tiempo. No registra nada. */
export function isLimited(key, max, windowMs, now = Date.now()) {
  return recent(key, windowMs, now).length >= max;
}

/** Registra un intento. */
export function hit(key, windowMs, now = Date.now()) {
  const list = recent(key, windowMs, now);
  list.push(now);
  buckets.set(key, list);
}

/** Registra el intento y dice si todavía estaba dentro del límite. */
export function allow(key, max, windowMs, now = Date.now()) {
  if (isLimited(key, max, windowMs, now)) return false;
  hit(key, windowMs, now);
  return true;
}

export function resetLimits() {
  buckets.clear();
}

// Limpieza de intentos viejos cada 10 minutos para no acumular memoria
setInterval(() => {
  const now = Date.now();
  for (const key of buckets.keys()) recent(key, 60 * 60_000, now);
}, 10 * 60_000).unref();
