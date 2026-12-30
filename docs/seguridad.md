# Seguridad

- **Contraseñas:** se guardan cifradas con scrypt; nadie puede verlas, ni la administración. La que cada usuario elige
  debe tener al menos 8 caracteres, una mayúscula, una minúscula, un número y un carácter especial; la app muestra si
  es débil, media o segura y el servidor rechaza las que no cumplen.
- **Sesión:** token JWT con el rol, válido 12 horas, firmado con `JWT_SECRET`, que se define en el servidor y
  nunca va en el código.
- **Roles:** cada ruta de la API exige el rol permitido (`requireRole`); la app muestra solo las secciones del rol.
- **Bloqueo:** la cuenta se bloquea a los 5 intentos fallidos; la administración la desbloquea.
- **Límite de intentos por equipo:** desde una misma dirección IP se aceptan hasta 20 intentos fallidos de inicio de
  sesión cada 15 minutos (sumando todas las cuentas, `LOGIN_IP_LIMIT`); después responde «espere 15 minutos».
- **Recuperación de contraseña sin abuso:** «¿Olvidó su contraseña?» avisa a la administración una sola vez por usuario
  cada 15 minutos y acepta máximo 5 solicitudes por equipo en ese tiempo, para que nadie la llene de avisos ni gaste
  el cupo de correos.
- **Inyección SQL:** todas las consultas usan parámetros de la librería `postgres` (el dato nunca se pega dentro del
  texto de la consulta).
- **Sin acceso directo a la base de datos:** la app nunca se conecta a Neon; todo pasa por la API, que revisa la sesión
  y el rol. Por eso no se necesita seguridad por fila (RLS) como en Supabase.
- **Clave temporal:** al restablecer una contraseña, el usuario debe cambiarla al entrar; lo mismo con las claves
  iniciales de una instalación nueva (administradores, guarda y residentes).
- **Credenciales fuera del repositorio:** las del sistema publicado no se escriben en el README ni en el código.
- **Respaldos restaurables:** `scripts/restaurar.js` los carga en una base de prueba y verifica tabla por tabla.
- **Alertas automáticas a la administración:**
  - la misma placa rechazada 3 veces en 30 minutos;
  - un usuario que elimina 5 registros en 10 minutos;
  - un administrador que inicia sesión entre las 10:00 p. m. y las 5:00 a. m.
- **Ingresos e ingreso anterior:** cada inicio de sesión queda en la auditoría y cada usuario ve en su perfil cuándo
  entró la vez anterior; la administración ve el último ingreso de cada cuenta en su ficha (no en la lista).
- **Transporte:** HTTPS entre la app y la API, y SSL entre la API y la base de datos.
- **Datos personales:** aviso de privacidad obligatorio según la Ley 1581 de 2012 (ver [Aviso de privacidad](aviso-privacidad.md))
  y [Política de tratamiento de datos personales](politica-tratamiento-datos.md), con el dato de discapacidad como dato
  sensible y opcional.
