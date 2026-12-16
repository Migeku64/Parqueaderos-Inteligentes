# Requerimientos no funcionales

| Código | Cómo se cumple | Estado |
|---|---|---|
| RNF 01 Disponibilidad | Funciona desde cualquier red | Parcial: Render gratuito se apaga sin uso |
| RNF 02 Seguridad | HTTPS, SSL con la base y contraseñas cifradas | Completo |
| RNF 03 Tiempo de respuesta | Medido: 261 ms de promedio y 515 ms de máximo (ver [Pruebas](pruebas.md)) | Completo con la medición |
| RNF 04 Compatibilidad móvil | Una sola app para Android, iOS y Windows | Completo |
| RNF 05 Tolerancia a fallos | Transacciones y bloqueo por placa | Completo |
| RNF 06 Escalabilidad cloud | API sin estado y servicios en la nube | Completo |
| RNF 07 Integridad de datos | Llaves foráneas, CHECK, UNIQUE e índices únicos | Completo |
| RNF 08 Respaldo automático | Igual que el RF 10 | Completo |
| RNF 09 Control de roles | Cada ruta exige el rol y el menú cambia por rol | Completo |
| RNF 10 Persistencia de sesiones | Sesión de 12 horas guardada en el dispositivo | Completo |
| RNF 11 Disponibilidad continua | Igual que el RNF 01 | Parcial: plan gratuito |
| RNF 12 Mantenibilidad | Código por módulos y pruebas automáticas | Completo |
| RNF 13 Portabilidad | Android, iOS y Windows | Parcial: sin versión web oficial |
| RNF 14 Interfaz intuitiva | Menú por rol, colores por estado, modo oscuro, cuatro tamaños de letra, estados con ícono y nombre (no solo color), en español | Completo |
| RNF 15 Protección contra accesos | Bloqueo, alertas, registro de ingresos en la auditoría, último ingreso en la ficha de la cuenta, ingreso anterior y aviso de privacidad | Completo |
