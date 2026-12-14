# Arquitectura

El sistema tiene tres partes, todas en la nube salvo la app, que se instala en cada equipo.

| Parte | Tecnología | Dónde está | Para qué |
|---|---|---|---|
| Frontend | Flutter (un solo código) | App para Windows, Android e iOS | Lo que ve y usa cada rol |
| Backend | Node.js (API REST + WebSocket) | Render | Reglas del negocio, sorteo, seguridad y avisos |
| Base de datos | PostgreSQL | Neon | Residentes, ciclos, movimientos, auditoría y respaldos |
| Correo | Brevo (API por HTTPS) | Servicio externo | Avisos y respaldos por correo electrónico |

## Comunicación

- La app habla con la API por **HTTPS** para las peticiones normales y por **WebSocket** para los cambios en vivo
  (por ejemplo, cuando una celda se ocupa el mapa cambia de color en todos los equipos sin recargar).
- La API se conecta a Neon con una conexión cifrada (SSL). La app nunca se conecta directo a la base de datos.
- Los correos salen por la API de Brevo porque el plan gratuito de Render bloquea el envío por SMTP.

## Por qué estas tecnologías

- **Flutter:** un solo código para PC y celular (RNF 04).
- **Node.js:** liviano y apropiado para tiempo real. El servidor usa una sola librería externa, el conector a PostgreSQL;
  el enrutador, el WebSocket y la exportación a PDF y Excel son propios.
- **PostgreSQL en Neon:** base relacional con integridad garantizada y plan gratuito en la nube.
- **Render:** publica la API con HTTPS sin administrar servidores. En el plan gratuito el servidor se apaga a los
  15 minutos sin uso y el primer ingreso tarda unos segundos en despertarlo.
