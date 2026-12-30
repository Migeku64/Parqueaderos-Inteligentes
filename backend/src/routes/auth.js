// Autenticación (RF11), recuperación de credenciales (RF12), bloqueo (RF18).
import { sql } from '../db.js';
import { HttpError, required } from '../http.js';
import { config } from '../config.js';
import { ANY, signToken, verifyPassword, hashPassword, validateStrongPassword } from '../auth.js';
import { audit, notify } from '../events.js';
import { checkNightAdminLogin, runCheck } from '../services/alerts.js';
import { allow, clientIp, hit, isLimited } from '../services/ratelimit.js';

const QUINCE_MIN = 15 * 60_000;

const publicUser = (u) => ({
  id: u.id,
  username: u.username,
  full_name: u.full_name,
  role: u.role,
  resident_id: u.resident_id,
  must_change_password: u.must_change_password,
  privacy_accepted_at: u.privacy_accepted_at ?? null,
});

/**
 * Ingreso anterior al de la sesión actual (lo que bancos y correos muestran como
 * «su último acceso fue…»). Se toma de la auditoría: el inicio de sesión más reciente
 * es el de esta sesión, así que se devuelve el que va antes. null si es el primero.
 */
async function previousLogin(userId) {
  const [row] = await sql`
    SELECT realizado_en FROM auditoria
    WHERE cuenta_usuario_id = ${userId} AND accion = 'login'
    ORDER BY realizado_en DESC OFFSET 1 LIMIT 1`;
  return row?.performed_at ?? null;
}

const userWithPrevious = async (u) => ({ ...publicUser(u), previous_login_at: await previousLogin(u.id) });

export default function authRoutes(r) {
  r.post('/auth/login', async (ctx) => {
    required(ctx.body, ['username', 'password']);
    // Límite por equipo: muchos intentos fallidos desde la misma IP (con cualquier usuario) se frenan 15 minutos
    const ipKey = `login:${clientIp(ctx.req)}`;
    if (isLimited(ipKey, config.loginIpLimit, QUINCE_MIN)) {
      throw new HttpError(429, 'Demasiados intentos fallidos desde este equipo. Espere 15 minutos e intente de nuevo.');
    }
    const username = String(ctx.body.username).trim().toLowerCase();
    const [u] = await sql`SELECT * FROM cuenta_usuario WHERE lower(usuario) = ${username}`;
    const fail = () => {
      hit(ipKey, QUINCE_MIN);
      return new HttpError(401, 'Usuario o contraseña incorrectos');
    };
    if (!u || !u.is_active) throw fail();
    if (u.is_blocked) throw new HttpError(423, 'Usuario bloqueado. Comuníquese con la administración.');

    const ok = await verifyPassword(ctx.body.password, u.password_hash);
    if (!ok) {
      hit(ipKey, QUINCE_MIN);
      const attempts = u.failed_attempts + 1;
      const block = attempts >= config.maxFailedLogins;
      await sql`UPDATE cuenta_usuario SET intentos_fallidos = ${attempts}, bloqueado = ${block} WHERE id = ${u.id}`;
      await audit(null, u.id, 'login_fallido', 'cuenta_usuario', u.id, { attempts });
      if (block) {
        await audit(null, u.id, 'usuario_bloqueado', 'cuenta_usuario', u.id, { motivo: 'intentos fallidos' });
        await notify({
          role: 'admin',
          title: 'Usuario bloqueado',
          body: `El usuario ${u.username} fue bloqueado por ${attempts} intentos fallidos de inicio de sesión.`,
          kind: 'alerta',
        });
        throw new HttpError(423, 'Usuario bloqueado por intentos fallidos. Comuníquese con la administración.');
      }
      throw new HttpError(401, 'Usuario o contraseña incorrectos');
    }
    await sql`UPDATE cuenta_usuario SET intentos_fallidos = 0, ultimo_ingreso_en = now() WHERE id = ${u.id}`;
    await audit(null, u.id, 'login', 'cuenta_usuario', u.id);
    await runCheck(checkNightAdminLogin(u));
    return { token: signToken({ sub: u.id, role: u.role }), user: await userWithPrevious(u) };
  });

  r.get('/auth/me', ANY, async (ctx) => ({ user: await userWithPrevious(ctx.user) }));

  // Aviso de privacidad (Ley 1581 de 2012): se guarda la fecha en que el usuario lo aceptó,
  // como prueba de la autorización, y queda en la auditoría
  r.post('/auth/privacy/accept', ANY, async (ctx) => {
    const [u] = await sql`
      UPDATE cuenta_usuario SET privacidad_aceptada_en = COALESCE(privacidad_aceptada_en, now())
      WHERE id = ${ctx.user.id} RETURNING *`;
    await audit(null, ctx.user.id, 'aceptar_privacidad', 'cuenta_usuario', ctx.user.id);
    return { user: await userWithPrevious(u) };
  });

  r.post('/auth/change-password', ANY, async (ctx) => {
    required(ctx.body, ['current_password', 'new_password']);
    validateStrongPassword(ctx.body.new_password);
    const [u] = await sql`SELECT hash_contrasena FROM cuenta_usuario WHERE id = ${ctx.user.id}`;
    if (!(await verifyPassword(ctx.body.current_password, u.password_hash))) {
      throw new HttpError(400, 'La contraseña actual no es correcta');
    }
    const hash = await hashPassword(ctx.body.new_password);
    await sql`UPDATE cuenta_usuario SET hash_contrasena = ${hash}, debe_cambiar_contrasena = FALSE WHERE id = ${ctx.user.id}`;
    await audit(null, ctx.user.id, 'cambio_contrasena', 'cuenta_usuario', ctx.user.id);
    return { ok: true, message: 'Contraseña actualizada' };
  });

  // Solicitud de recuperación: notifica a la administración, que genera una clave temporal.
  r.post('/auth/forgot', async (ctx) => {
    required(ctx.body, ['username']);
    const message = 'Si el usuario existe, la administración recibió la solicitud y le entregará una contraseña temporal.';
    // Máximo 5 solicitudes por equipo cada 15 minutos
    if (!allow(`forgot:${clientIp(ctx.req)}`, 5, QUINCE_MIN)) {
      throw new HttpError(429, 'Demasiadas solicitudes desde este equipo. Espere 15 minutos e intente de nuevo.');
    }
    const username = String(ctx.body.username).trim().toLowerCase();
    const [u] = await sql`SELECT id, usuario, nombre_completo FROM cuenta_usuario WHERE lower(usuario) = ${username}`;
    // Una sola solicitud por usuario cada 15 minutos: si ya hay una reciente, no se repite el aviso a la administración
    const [reciente] = u
      ? await sql`SELECT 1 FROM auditoria WHERE cuenta_usuario_id = ${u.id} AND accion = 'solicitud_recuperacion'
                    AND realizado_en > now() - interval '15 minutes' LIMIT 1`
      : [];
    if (u && !reciente) {
      await notify({
        role: 'admin',
        title: 'Solicitud de recuperación de contraseña',
        body: `${u.full_name || u.username} (${u.username}) solicitó restablecer su contraseña. Use "Restablecer contraseña" en Usuarios.`,
        kind: 'recuperacion',
      });
      await audit(null, u.id, 'solicitud_recuperacion', 'cuenta_usuario', u.id);
    }
    return { ok: true, message };
  });
}
