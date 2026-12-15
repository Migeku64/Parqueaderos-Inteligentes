# API

Dirección pública: `https://parqueadero-api-ynr1.onrender.com`. Todas las rutas, salvo las públicas,
requieren el encabezado `Authorization: Bearer <token>`.

Permisos: **ADMIN** (administrador), **STAFF** (administrador o guarda), **RESIDENT** (residente),
**ANY** (cualquier usuario con sesión).

| Método | Ruta | Permiso | Uso |
|---|---|---|---|
| GET | `/health` | Público | Estado de la API y de la base de datos |
| POST | `/auth/login` | Público | Iniciar sesión |
| POST | `/auth/forgot` | Público | Solicitar recuperación de contraseña |
| GET | `/auth/me` | ANY | Usuario actual e ingreso anterior |
| POST | `/auth/change-password` | ANY | Cambiar contraseña |
| POST | `/auth/privacy/accept` | ANY | Aceptar el aviso de privacidad |
| GET/POST/PATCH/DELETE | `/users` | ADMIN | Usuarios, bloqueo y restablecer contraseña |
| GET/POST/PUT/DELETE | `/residents` | STAFF / ADMIN | Residentes, filtros y vehículos |
| POST | `/residents/:id/paid` | ADMIN | Marcar al día |
| GET | `/vehicles` | STAFF | Buscar vehículos y sugerencias de placa |
| GET/POST/PATCH/DELETE | `/spots` | ANY / ADMIN | Celdas y mapa |
| GET/POST/PATCH/DELETE | `/cycles` | STAFF / ADMIN | Ciclos con fecha y hora del sorteo |
| POST | `/cycles/:id/draw/preview` | ADMIN | Simular sorteo |
| POST | `/cycles/:id/draw` | ADMIN | Sorteo real |
| POST | `/cycles/:id/activate` · `/close` | ADMIN | Activar o finalizar ciclo |
| GET/POST | `/assignments` | STAFF / ADMIN | Asignaciones manuales |
| GET/POST | `/movements` | STAFF | Entradas y salidas |
| POST | `/movements/reader` | Llave de dispositivo | Lectura automática de placas |
| GET | `/dashboard` | STAFF | Indicadores del panel |
| GET | `/checklist` | ADMIN | Lista de revisión: qué está listo, qué revisar y qué falta |
| GET | `/reports/:type` | ADMIN | Reportes en JSON, PDF, Excel o CSV |
| GET | `/me/summary` | RESIDENT | Vista del residente |
| GET/POST/DELETE | `/notifications` | ANY | Notificaciones |
| GET | `/audit` | ADMIN | Auditoría |
| GET/POST | `/backups` | ADMIN | Respaldos |

Además, `/ws?token=...` abre el WebSocket de tiempo real.
