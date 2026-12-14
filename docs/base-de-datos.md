# Base de datos

PostgreSQL en Neon. La estructura completa está en `backend/db/schema.sql`; tablas y columnas en español.
Al desplegar, `scripts/migrate.js` aplica el esquema y agrega las columnas nuevas sin perder datos.

| Tabla | Para qué sirve | Se relaciona con |
|---|---|---|
| `vivienda` | Las casas del conjunto | — |
| `residente` | Las personas que viven en cada casa (propietario o arrendatario) | vivienda |
| `vehiculo` | Carros, camionetas y motos | residente |
| `celda` | Los espacios del parqueadero | — |
| `ciclo` | Los períodos de rotación de 2 a 6 meses, con fecha y hora del sorteo | — |
| `asignacion` | Quién tiene qué celda en cada ciclo | ciclo, residente, vehículo, celda |
| `cuenta_usuario` | Los usuarios que inician sesión | residente |
| `movimiento_vehiculo` | Cada entrada y salida | vehículo, celda, asignación, usuario |
| `notificacion` | Los avisos de la app y del correo | usuario |
| `auditoria` | El registro de cada acción importante | usuario |
| `respaldo` | Las copias de seguridad | — |

## Relaciones

Una vivienda tiene residentes; cada residente tiene vehículos y puede tener una cuenta de usuario; en cada ciclo,
una asignación une a un residente y su vehículo con una celda; cada movimiento registra la entrada o salida de ese
vehículo; la auditoría, las notificaciones y los respaldos llevan el control.

## Integridad (RNF 07)

- Llaves foráneas entre tablas.
- Placa y documento únicos.
- Restricciones CHECK: rol (administrador, guarda o residente), tipo de residente (propietario o arrendatario),
  duración máxima del ciclo y fechas válidas.
- Índices únicos: una celda no se asigna a dos personas en el mismo ciclo y solo hay un ciclo activo a la vez.
