# Despliegue

## Base de datos (Neon)

1. Crear el proyecto en Neon y copiar la cadena de conexión.
2. No hace falta crear tablas a mano: el servidor aplica `backend/db/schema.sql` al arrancar.

## API (Render)

El archivo `render.yaml` crea el servicio con *New → Blueprint*. El comando de inicio es
`node scripts/migrate.js && node scripts/seed.js && node src/server.js`. Cada `git push` vuelve a desplegar.

Variables de entorno principales (los valores nunca se suben al repositorio):

| Variable | Para qué |
|---|---|
| `DATABASE_URL` | Conexión a Neon |
| `DATABASE_SSL` | `true` para Neon |
| `JWT_SECRET` | Firma de los tokens (Render la genera) |
| `BACKUP_INTERVAL_HOURS` | Horas entre respaldos automáticos (24) |
| `BREVO_API_KEY`, `EMAIL_FROM`, `EMAIL_ADMINS` | Correo con Brevo |
| `MAX_FAILED_LOGINS` | Intentos antes del bloqueo (5) |

## Correo (Brevo)

Crear la cuenta, verificar el remitente, crear la clave de la API y ponerla en `BREVO_API_KEY`.
Probar con `npm run correo:prueba -- correo@ejemplo.com`.

## App

- Windows: `INSTALAR_WINDOWS.bat` dentro de `app/`.
- Android: `flutter build apk --release`.
- iOS: en un Mac con Xcode (ver README).
