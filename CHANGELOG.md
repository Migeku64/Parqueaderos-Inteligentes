# Historial de cambios

## Diciembre de 2026

- Las tarjetas «Ciclo actual», «Entradas de los últimos 7 días», «Últimos movimientos», «Próximo sorteo» y «Mi parqueadero» llevan a su sección al tocarlas.
- Seguridad: límite de intentos fallidos de inicio de sesión por equipo y de solicitudes de recuperación; política de tratamiento de datos y aviso de privacidad con datos sensibles y tiempo de conservación.
- Reloj digital con segundos al lado del A+, también en el inicio de sesión (en el celular, en Control de acceso), con calendario y formato de 12 o 24 horas, y la hora exacta del registro en la tarjeta del resultado.
- Pantalla de bienvenida animada al abrir la app y arranque de Android con el color y el logo del conjunto.
- «Solo consultar placa» con sonido y destello propios.
- Flechas arriba y abajo (y Re Pág / Av Pág) desplazan la pantalla en la app de Windows.
- Mi parqueadero: tarjeta con la fecha en que vence la celda asignada y los días que le quedan.
- Salidas: se libera la celda donde entró el vehículo, aunque al residente ya le hayan cambiado la celda en el ciclo actual.
- Usuarios: la ficha de cada cuenta (al tocarla) muestra el último ingreso, solo para la administración.
- Alerta de exceso de tiempo de uso (HU-003): si un vehículo sigue en una celda cuando su asignación ya terminó, se avisa a la administración y al guarda y queda en la auditoría.
- Reportes: filtro por casa del residente (HU-015).
- Contraseña segura al cambiarla: ver u ocultar, medidor débil/media/segura y requisitos (8 caracteres, mayúscula, minúscula, número y carácter especial).
- Claves iniciales temporales para todas las cuentas de una instalación nueva; credenciales fuera del README.
- Restauración de respaldos: script `restaurar.js` y prueba automática de restauración completa.
- F5 o Ctrl+R recargan los datos de la pantalla en la app de Windows.
- Usuarios: la lista ya no muestra cuándo ingresó cada cuenta; los ingresos quedan solo en la auditoría.
- Tamaño de letra (pequeña, mediana, grande o muy grande) con el botón A+ en la barra superior y en el inicio de sesión; la app lo recuerda.
- Lista de revisión para el administrador: servidor, celdas, residentes, ciclo, sorteo, guardas, tiempo excedido, deudas, respaldo y correo, con «Arreglar».
- Fechas calculadas en hora de Colombia: «hoy», la gráfica de 7 días, los filtros por fecha y los recordatorios (la base trabaja en UTC).
- Mapa: la celda asignada cuyo carro salió cuenta como libre en «Celdas libres», que lleva al mapa filtrado.
- Hora del sorteo configurable por ciclo; aviso «Sorteo reprogramado»; sorteo automático a la hora exacta.
- Aviso de privacidad obligatorio al iniciar sesión (Ley 1581 de 2012), con la fecha de aceptación como prueba.
- Próximo sorteo en el Inicio del administrador.
- Tipo de residente en «Mi parqueadero» y en el reporte de asignaciones.
- Fechas en formato día/mes/año en los avisos.
- Calendario y reloj en español.
- README con el equipo y las novedades; documentación en `docs/`.

## Noviembre de 2026

- Propietario o arrendatario en los residentes.
- Último ingreso de cada cuenta e ingreso anterior en el perfil.
- Deslizar notificaciones para marcarlas como leídas o borrarlas.
- Respaldo automático según la fecha del último, con el motivo si falla el correo.
- Control de acceso con sugerencias de placa, destello, sonido y contador de vehículos dentro.
- Filtro «Con deuda», «Marcar al día» y alerta de deuda para residentes con celda.
- Eliminar celdas con historial desde la app.
