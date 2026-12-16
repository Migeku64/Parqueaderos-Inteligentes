# Requerimientos funcionales

Los 20 requerimientos funcionales están implementados.

| Código | Cómo se cumple | Dónde se ve |
|---|---|---|
| RF 01 Registro de residentes | Crear, editar y buscar; documento único; propietario o arrendatario; marcar al día | Residentes |
| RF 02 Registro de vehículos | Vehículos por residente; placa validada y única | Ficha del residente |
| RF 03 Gestión de asignaciones | Sorteo con IPA o asignación manual con motivo | Ciclos y sorteos, Mapa |
| RF 04 Consulta de disponibilidad | Mapa por colores; el residente lo ve sin datos de otros | Mapa / Disponibilidad |
| RF 05 Registro de entradas y salidas | Placa con sugerencias, validación, destello y sonido | Control de acceso |
| RF 06 Generación de reportes | Cuatro reportes con filtros de fechas | Reportes |
| RF 07 Gestión de usuarios | Roles, activación, desactivación, cuentas sin uso y ficha con el último ingreso | Usuarios |
| RF 08 Validación de disponibilidad | Conteo de celdas libres y una celda por persona y ciclo | Simular sorteo |
| RF 09 Consulta de historial | Movimientos, asignaciones e IPA del residente | Movimientos, Sorteos |
| RF 10 Respaldo automático | Cada 24 h; los últimos 30 en la nube y uno al correo | Auditoría y respaldos |
| RF 11 Inicio de sesión | Contraseña cifrada con scrypt y token JWT | Login |
| RF 12 Recuperación de contraseña | Solicitud a la administración y clave temporal | Login, Usuarios |
| RF 13 Notificaciones automáticas | App y correo: sorteo, resultado, inicio y fin del ciclo | Campana |
| RF 14 Dashboard administrativo | Indicadores, ciclo actual y próximo sorteo | Inicio |
| RF 15 Auditoría | Acción, usuario, fecha y detalle; informe semanal | Auditoría y respaldos |
| RF 16 Parqueaderos ocupados | Mapa en tiempo real por WebSocket | Mapa |
| RF 17 Gestión de ciclos | De 2 a 6 meses, uno activo, fecha y hora del sorteo | Ciclos y sorteos |
| RF 18 Bloqueo de usuarios | Automático a los 5 intentos fallidos y manual | Usuarios |
| RF 19 Exportación de reportes | PDF, Excel y CSV | Reportes |
| RF 20 Registro de actividad | Auditoría, respaldos y notificaciones | Auditoría y respaldos |
