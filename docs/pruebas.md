# Pruebas

## Pruebas automáticas

| Parte | Cantidad | Cómo se ejecutan |
|---|---|---|
| Servidor | 26 | `cd backend` y `npm test` (usa una base PostgreSQL de prueba) |
| App | 16 | `cd app` y `flutter test` |

Las pruebas del servidor recorren las reglas contra una base real: sorteo e IPA, permisos por rol, entradas y
salidas, bloqueo, respaldos, notificaciones, sorteo automático a la hora programada, aviso de privacidad, reportes y lista de revisión. Una prueba verifica que el último día de la gráfica del Inicio sea hoy en hora de
Colombia, aunque la base trabaje en UTC.

## Tiempo de respuesta (RNF 03)

Medición del 13 de diciembre de 2026: 20 consultas a `/health` (que incluye una consulta a la base de datos) desde un
PC con internet residencial.

| Promedio | Máximo |
|---|---|
| 261 ms | 515 ms |

Para repetirla: `powershell -File backend/scripts/medir_respuesta.ps1`. El primer ingreso después de un rato sin uso
tarda más porque el plan gratuito de Render apaga el servidor.
