# Seguridad

- **Contraseñas:** se guardan cifradas con scrypt; nadie puede verlas, ni la administración. La que cada usuario elige
  debe tener al menos 8 caracteres, una mayúscula, una minúscula, un número y un carácter especial; la app muestra si
  es débil, media o segura y el servidor rechaza las que no cumplen.
- **Sesión:** token JWT con el rol, válido 12 horas, firmado con `JWT_SECRET`, que se define en el servidor y
  nunca va en el código.
- **Roles:** cada ruta de la API exige el rol permitido (`requireRole`); la app muestra solo las secciones del rol.
- **Bloqueo:** la cuenta se bloquea a los 5 intentos fallidos; la administración la desbloquea.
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
- **Datos personales:** aviso de privacidad obligatorio según la Ley 1581 de 2012 (ver [Aviso de privacidad](aviso-privacidad.md)).
