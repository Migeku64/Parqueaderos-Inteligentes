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

## Restaurar un respaldo (prueba)

Se hace en una **rama de prueba de Neon**, nunca en la base de producción:

1. En Neon: *Branches* → *Create branch* (por ejemplo `prueba-restauracion`) y copiar su cadena de conexión.
2. Descargar un respaldo: el .zip que llega al correo o el JSON desde *Auditoría y respaldos*.
3. En PowerShell, dentro de `backend/`:
   ```powershell
   $env:RESTORE_DATABASE_URL = "<cadena de la rama de prueba>"
   node scripts/restaurar.js "C:\ruta\respaldo.zip"              # solo muestra qué haría
   node scripts/restaurar.js "C:\ruta\respaldo.zip" --confirmar  # restaura y compara tabla por tabla
   ```
4. Al final debe decir «RESTAURACIÓN CORRECTA». Después se puede borrar la rama.

El script se niega a restaurar en la misma base de `backend/.env` y hace todo en una transacción.

## Antes de publicar

- Definir `JWT_SECRET` en Render (con *Blueprint* se genera sola).
- Cambiar las claves iniciales de todas las cuentas; el sistema obliga a hacerlo en el primer ingreso.
