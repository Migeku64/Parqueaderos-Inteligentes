# Backend

API REST en Node.js organizada en tres capas: **rutas** (reciben la petición y revisan el rol),
**servicios** (la lógica, como el sorteo) y **base de datos**.

```
backend/src/
├── server.js        arranca la API y las tareas programadas
├── app.js           registra todas las rutas
├── http.js          enrutador propio, JSON, CORS y errores
├── ws.js            WebSocket para el tiempo real
├── auth.js          contraseñas (scrypt), token JWT y roles
├── db.js            conexión a PostgreSQL
├── config.js        variables de entorno
├── events.js        auditoría, notificaciones y eventos en vivo
├── naming.js        equivalencia entre columnas de la base y campos de la API
├── fechas.js        fechas y horas en formato de Colombia para los avisos
├── routes/          una ruta por módulo (auth, users, residents, spots, cycles, movements, reports, misc)
└── services/        draw, drawRunner, backup, email, export, zip, alerts, auditReport
```

## Cómo viaja una petición

1. La app envía la petición con su token.
2. `http.js` busca la ruta.
3. `auth.js` revisa que el rol tenga permiso.
4. La ruta valida los datos y llama al servicio.
5. Se lee o escribe en PostgreSQL (en una transacción cuando hay varios cambios).
6. `events.js` registra la auditoría y avisa por WebSocket a las pantallas abiertas.
7. La respuesta vuelve en JSON.

## Tareas programadas (server.js)

| Tarea | Frecuencia |
|---|---|
| Sorteo automático | Revisa cada minuto si un ciclo llegó a su fecha y hora de sorteo |
| Respaldo | Al encender y cada 15 minutos revisa si pasaron 24 horas desde el último |
| Recordatorios de ciclo | Cada 6 horas; avisa 7 días antes del fin del ciclo |
| Informe de auditoría | Semanal, para la administración |
