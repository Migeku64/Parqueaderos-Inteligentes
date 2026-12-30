# Nueva Castilla Etapa 3 Parking

Sistema para la gestión y asignación de parqueaderos comunitarios (trabajo de grado, Ingeniería de Software – UMB).

| Parte | Tecnología | Carpeta |
|---|---|---|
| App para **Android, iOS y Windows** | Flutter (un solo código) | `app/` |
| API REST + tiempo real (WebSocket) | Node.js 20+ | `backend/` |
| Base de datos | PostgreSQL 14+ | `backend/db/schema.sql` |

Roles: **Administrador**, **Guarda de seguridad** y **Residente** (Tabla 1 del documento).

## Equipo

| Integrante | Parte del proyecto |
|---|---|
| **Ariadna Cardona Martínez** | La aplicación, la portería (control de acceso) y la integración de todo |
| **Julián Mauricio Montoya Rodríguez** | La administración (residentes, ciclos, reportes, usuarios) y el frontend en Flutter |
| **Miguel Ángel Pinilla Báez** | El backend (API en Node.js, tiempo real, respaldos) y la base de datos en PostgreSQL |

---

## 1. Requisitos (instalar una vez)

1. **Android Studio** (última versión) → https://developer.android.com/studio
2. **Flutter SDK** → https://docs.flutter.dev/get-started/install/windows
   - Descomprima Flutter en `C:\src\flutter` y agregue `C:\src\flutter\bin` a la variable `Path`.
   - En una terminal ejecute `flutter doctor` y siga lo que indique (aceptar licencias: `flutter doctor --android-licenses`).
3. En Android Studio: **File → Settings → Plugins → Marketplace**, busque **Flutter**, instálelo (instala también Dart) y reinicie.
4. **Node.js 20 o superior** → https://nodejs.org
5. **PostgreSQL** (ustedes ya lo usan con pgAdmin 4).
6. Solo para la versión de Windows: **Visual Studio Community** (2022 o 2026) con la carga de trabajo *"Desarrollo para el escritorio con C++"*.
   Si también tiene SQL Server Management Studio, desinstálelo antes de compilar: Flutter lo confunde con Visual Studio.

---

## 2. Poner a funcionar el backend (API)

**Forma fácil (Windows):**
1. Abra la carpeta `backend` y haga doble clic en **`INSTALAR.bat`**. Le pedirá la contraseña de PostgreSQL
   (la misma de pgAdmin); crea el archivo `.env`, instala dependencias, **crea la base `parqueadero`**, las tablas y los datos de demostración.
2. Doble clic en **`INICIAR.bat`** y deje esa ventana abierta mientras usa la app.
3. Abra http://localhost:3000/health en el navegador: debe responder `{"status":"ok"...}`.
4. En pgAdmin: clic derecho en *Databases* → *Refresh* y verá la base `parqueadero` con sus tablas.

> **Tablas de la base de datos:** `vivienda`, `residente`, `vehiculo`, `celda`, `ciclo`, `asignacion`,
> `cuenta_usuario`, `movimiento_vehiculo`, `notificacion`, `auditoria` y `respaldo`. Si la base ya existía,
> `INICIAR.bat`, `npm run db:migrate` o el despliegue en Render la actualizan solos **sin perder datos**.

**Forma manual:** copie `backend/.env.example` como `backend/.env`, ponga su clave en `DATABASE_URL` y ejecute
`npm install`, `npm run db:reset` y `npm start` dentro de `backend/`.

Usuarios de una instalación nueva (los crea `backend/scripts/seed.js` con datos de demostración):

| Rol | Usuario |
|---|---|
| Administradores (autores) | `mpinilla`, `acardona`, `jmontoya` (y `admin`) |
| Guarda | `guarda` |
| Residentes (casas 1 a 300) | `casa` + número de casa: `casa150`, `casa201`, `casa101`… |

Las claves iniciales están en `seed.js` y son **temporales**: cada cuenta debe cambiarla en su primer ingreso.
Las credenciales del sistema publicado no se escriben aquí; la administración las entrega en persona.

---

## 3. Abrir y ejecutar la app en Android Studio

1. **File → Open…** y seleccione la carpeta **`app`** (no la raíz del proyecto).
2. Abra la **Terminal** de Android Studio (abajo) y ejecute **una sola vez**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\configurar_plataformas.ps1
   ```
   Esto genera las carpetas `android/` y `windows/` que Flutter necesita y descarga las dependencias
   (no borra el código de `lib/`).
3. Cree un emulador: **Tools → Device Manager → Create Device** (por ejemplo Pixel 7, Android 14).
4. Seleccione el emulador en la barra superior y pulse **Run ▶** (o `flutter run` en la terminal).
5. En la pantalla de inicio, el engranaje ⚙ (arriba a la derecha) permite cambiar la dirección del servidor:

| Dónde corre la app | Dirección del servidor |
|---|---|
| **Cualquier dispositivo, cualquier red (por defecto)** | `https://parqueadero-api-ynr1.onrender.com` |
| Emulador de Android con backend local | `http://10.0.2.2:3000` |
| Windows con backend local | `http://localhost:3000` |
| Celular real en la misma red Wi-Fi | `http://IP-DE-SU-PC:3000` (vea la IP con `ipconfig`) |

> La API en la nube usa el plan gratuito de Render: si nadie la usa por 15 minutos se "duerme" y el primer ingreso tarda ~50 segundos.

> Si usa un celular real, permita el puerto 3000 en el Firewall de Windows.

### Generar el APK (instalador Android)

```bash
flutter build apk --release
```
Queda en `app/build/app/outputs/flutter-apk/app-release.apk`. Cópielo al celular e instálelo.

### Generar la versión de Windows

En Android Studio elija el dispositivo **Windows (desktop)** y pulse Run, o:
```bash
flutter build windows --release
```
El programa queda en `app/build/windows/x64/runner/Release/` (comparta esa carpeta completa; el `.exe` necesita los archivos que lo acompañan).

### Generar la versión de iOS

Apple solo permite compilar apps de iPhone en un **Mac con Xcode**:
```bash
cd app
bash scripts/configurar_plataformas.sh   # genera ios/ y ajusta permisos
open ios/Runner.xcworkspace              # en Xcode: Signing & Capabilities → elegir su Apple ID
flutter run                              # con el iPhone conectado
```
Para instalarla en un iPhone hace falta firmarla con una cuenta de Apple (gratis para pruebas personales, o la cuenta de desarrollador para publicarla en la App Store).

**Sin Mac:** suba el proyecto a GitHub (ya tienen el repositorio `Parqueaderos-Inteligentes`). El flujo
`.github/workflows/build-apps.yml` compila automáticamente el **APK**, la versión de **Windows** y un **.ipa de iOS sin firmar**
y ejecuta las pruebas del backend. Los archivos se descargan en la pestaña **Actions → (ejecución) → Artifacts**.

---

## 4. Qué hace cada rol en la app

**Administrador**
- *Inicio*: celdas libres/ocupadas, entradas del día, ingresos rechazados, avance del ciclo, gráfico de 7 días.
- *Mapa*: las 50 celdas en tiempo real (libre / asignada / ocupada / inactiva); asignar o cancelar manualmente.
- *Residentes*: registrar, editar, buscar por cédula, nombre, casa o placa; propietario o arrendatario; vehículos; deuda y «Marcar al día»; puntaje administrativo; historial.
- *Ciclos y sorteos*: crear ciclos de 2 a 6 meses con **fecha y hora del sorteo**, sorteo automático, **simular el sorteo**, revisar/ajustar y confirmar, activar y finalizar ciclos.
- *Control de acceso* y *Movimientos*: igual que el guarda, más el historial completo.
- *Reportes*: ocupación, cumplimiento de ciclos, historial de asignaciones, entradas y salidas; **exportar a CSV (Excel)**.
- *Usuarios*: crear cuentas, cambiar roles, bloquear/desbloquear, restablecer contraseñas, ver las cuentas que nunca han ingresado y abrir la ficha de cada cuenta con su último ingreso.
- *Auditoría y respaldos*: registro de todas las acciones y copias de seguridad automáticas.

**Guarda de seguridad**
- Escribe la placa y pulsa **ENTRADA** o **SALIDA**. El sistema valida si el residente tiene celda vigente en el ciclo actual,
  le indica el número de celda y, si no está autorizado, registra el intento y alerta a la administración.

**Residente**
- *Mi parqueadero*: estado, casa, propietario o arrendatario, vehículo, turno (ACTIVO / PRÓXIMO / INACTIVO), celda, próximo sorteo y cuántos días le quedan a su celda asignada.
- *Sorteos*: turno actual, fecha del próximo sorteo, lote en uso, **su IPA y posición estimada**, historial.
- *Disponibilidad*: mapa de celdas sin datos personales de otros residentes.
- *Ayuda*: preguntas frecuentes.

---

## 5. El sorteo y la fórmula IPA (Ecuación 1)

```
IPA = (Te + Pa + Hn) / (Cu + 1)
```
- **Te**: meses de espera desde su último uso (o desde su registro), máximo 24.
- **Pa**: puntaje administrativo 0–5 (lo define la administración en la ficha del residente).
- **Hn**: de los últimos 6 ciclos, en cuántos **no** tuvo parqueadero.
- **Cu**: ciclos en los que ya usó el parqueadero.

Reglas de elegibilidad (Capítulo I): residente activo, **al día con la administración** (deuda = 0), con vehículo registrado,
**que no haya usado el parqueadero en el ciclo anterior** y con usuario no bloqueado. Las celdas para personas con discapacidad
se asignan primero a quienes las requieren.

Modos: **ponderado** (rifa con probabilidad proporcional a IPA + 1) o **por prioridad** (orden de IPA, empates al azar).
El administrador primero **simula**, revisa la propuesta (puede quitar personas) y luego **confirma**; los residentes reciben
una notificación con el resultado. Código: `backend/src/services/draw.js`.

---

## 6. Correspondencia con los requerimientos del documento

La numeración es la misma del documento (Anexo 10). El detalle está en [docs/requerimientos-funcionales.md](docs/requerimientos-funcionales.md)
y [docs/requerimientos-no-funcionales.md](docs/requerimientos-no-funcionales.md).

| Requerimiento | Dónde está |
|---|---|
| RF 01 Registro de residentes | Residentes · `POST/PUT /residents` |
| RF 02 Registro de vehículos | Ficha del residente · `/residents/:id/vehicles` |
| RF 03 Gestión de asignaciones | Ciclos y sorteos · `/cycles/:id/draw`, `/assignments` |
| RF 04 Consulta de disponibilidad | Mapa · `GET /spots` + WebSocket `/ws` |
| RF 05 Registro de entradas y salidas | Control de acceso · `POST /movements` |
| RF 06 Generación de reportes | Reportes · `/reports/:tipo` |
| RF 07 Gestión de usuarios | Usuarios · `/users` |
| RF 08 Validación de disponibilidad | Restricciones únicas en la base + validación en el sorteo y en las entradas |
| RF 09 Consulta de historial | Movimientos, asignaciones y sorteos del residente |
| RF 10 Respaldo automático | Cuando pasan 24 h desde el último + «Respaldar ahora» |
| RF 11 Inicio de sesión | Login · `/auth/login` (JWT, contraseñas con scrypt) |
| RF 12 Recuperación de contraseña | «¿Olvidó su contraseña?» + Restablecer en Usuarios |
| RF 13 Notificaciones automáticas | Campana 🔔 · sorteo, resultado, inicio y fin del ciclo, alertas |
| RF 14 Dashboard administrativo | Inicio (administrador) · `/dashboard` |
| RF 15 Auditoría | Auditoría y respaldos · `/audit` |
| RF 16 Parqueaderos ocupados | Mapa en tiempo real |
| RF 17 Gestión de ciclos | Ciclos y sorteos · `/cycles` (fecha y hora del sorteo) |
| RF 18 Bloqueo de usuarios | Automático a los 5 intentos fallidos + manual |
| RF 19 Exportación de reportes | PDF, Excel y CSV |
| RF 20 Registro de actividad | Auditoría, respaldos y notificaciones |
| RNF 04 Compatibilidad móvil | Flutter: Android, iOS y Windows |
| RNF 09 Control de roles | `requireRole` en la API + menús por rol |
| Adicional: lectura automática de placas | `POST /movements/reader` para cámaras lectoras de placas (encabezado `X-Device-Key`) |

---

## 7. Publicar la API en la nube (Render + Neon)

El archivo `render.yaml` permite crear el servicio en Render con *New → Blueprint*. Solo pide `DATABASE_URL` (la cadena de conexión de Neon).

### Pasos manuales (alternativa)

1. Cree una base PostgreSQL gestionada (Neon, Supabase o Render tienen plan gratuito).
2. Cree un *Web Service* en Render (o Railway) apuntando a la carpeta `backend/` con comando de inicio
   `node scripts/migrate.js && node src/server.js` y las variables `DATABASE_URL`, `DATABASE_SSL=true`, `JWT_SECRET`.
3. En la app, en el engranaje del login, ponga la URL `https://...` del servicio.

---

## 8. Notificaciones por correo (Brevo)

Además de la campanita de la app, el sistema envía cada notificación por **correo electrónico**:
a cada residente (al correo registrado en su ficha) y a la administración (a los correos de `EMAIL_ADMINS`).
Se usa la API de **Brevo** por HTTPS porque el plan gratuito de Render **bloquea el envío por SMTP**
(puertos 25, 465 y 587). El plan gratuito de Brevo permite 300 correos al día.

**Configurar (una vez):**
1. Cree una cuenta gratuita en https://www.brevo.com.
2. En **Senders, Domains & Dedicated IPs → Senders** agregue el correo remitente (por ejemplo un Gmail del
   proyecto) y confírmelo con el enlace que le llega.
3. En **SMTP & API → API Keys** cree una clave (empieza por `xkeysib-`).
4. Abra `backend/.env` y complete:
   ```
   BREVO_API_KEY=xkeysib-...
   EMAIL_FROM=correo-remitente-verificado@gmail.com
   EMAIL_ADMINS=correo1@gmail.com,correo2@gmail.com
   ```
5. Pruebe: dentro de `backend/` ejecute `npm run correo:prueba -- su-correo@gmail.com`.
6. Reinicie la API (`INICIAR.bat`). En Render, ponga las mismas variables en **Environment**.

> Los residentes de demostración tienen correos inventados (`@correo.com`). Para la sustentación ponga
> `EMAIL_REDIRECT_TO=su-correo@gmail.com`: todos los correos llegarán a esa dirección, con el destinatario
> original en el asunto. Si `BREVO_API_KEY` está vacío, el sistema funciona igual pero sin correos.

Correos que recibe el **residente**: sorteo programado, resultado del sorteo (celda asignada o lista de espera),
asignación manual o cancelada, inicio de su turno, aviso 7 días antes del fin del ciclo y fin del ciclo.
Correos de la **administración**: ingreso no autorizado, usuario bloqueado, solicitud de recuperación de
contraseña, ciclo por terminar y falla del respaldo automático.

---

## 9. Pruebas

```bash
cd backend
# usa una base separada para no borrar sus datos
DATABASE_URL=postgres://postgres:CLAVE@localhost:5432/parqueadero_test npm test     # 28 pruebas de integración
cd ../app
flutter test   # 18 pruebas
```
En Windows (PowerShell): `$env:DATABASE_URL="postgres://..."; npm test`.

## Estructura

```
backend/
  db/schema.sql            tablas (vivienda, residente, vehiculo, celda, ciclo, asignacion, cuenta_usuario,
                           movimiento_vehiculo, notificacion, auditoria, respaldo)
  src/naming.js            equivalencia entre columnas de la base y campos de la API
  src/routes/              endpoints REST por módulo
  src/services/draw.js     sorteo + IPA
  src/ws.js                WebSocket de tiempo real
  scripts/seed.js          datos de demostración
  test/api.test.js         pruebas
app/
  lib/core/                API, sesión, tiempo real, formato, tema
  lib/screens/admin/       pantallas del administrador
  lib/screens/guard/       control de acceso
  lib/screens/resident/    pantallas del residente
  lib/screens/shared/      mapa, movimientos, notificaciones
```

---

## Novedades

- **Más seguridad:** límite de intentos de inicio de sesión por equipo, «¿Olvidó su contraseña?» sin abuso (un aviso por usuario cada 15 minutos), y política completa de tratamiento de datos (Ley 1581) con el dato de discapacidad como sensible y opcional.
- **Reloj digital:** hora con segundos y fecha al lado del A+ en todas las pantallas (en el inicio de sesión, solo la hora) del computador y la web (en el celular va arriba de *Control de acceso*); al tocarlo se abre el calendario del mes y se puede elegir el formato de 12 o 24 horas, y la tarjeta del resultado dice a qué hora quedó registrada la entrada o la salida («Entrada registrada a las 8:05:32 p. m.»).
- **Pantalla de bienvenida:** al abrir la app aparece el logo con una animación, el nombre del conjunto y una barra de carga mientras se revisa la sesión; si el servidor está despertando, lo avisa. En Android el arranque ya no se ve en blanco.
- **Sonido de consulta:** «Solo consultar placa» tiene una campanita y un destello azul, distintos de los de entrada y salida.
- **Días que le quedan a la celda:** en *Mi parqueadero*, el residente ve hasta cuándo tiene su celda y cuántos días le quedan («Le quedan 106 días»); en la última semana se ve en ámbar, y la app le avisa 7 días antes del fin del ciclo.
- **Exceso de tiempo de uso:** si un vehículo sigue en una celda cuando su asignación ya terminó, el servidor avisa a la administración y al guarda (en la app y por correo), lo registra en la auditoría y lo muestra en la *Lista de revisión*. Al registrar la salida de esa placa se libera la celda donde estaba, aunque el residente ya tenga otra celda asignada.
- **Reportes por casa:** los reportes de ocupación, asignaciones y entradas y salidas se pueden filtrar por la casa del residente.
- **Contraseñas seguras:** al cambiar la contraseña, el ojo deja verla, una barra indica si es débil, media o segura, y solo se acepta con al menos 8 caracteres, una mayúscula, una minúscula, un número y un carácter especial (lo exige también el servidor).
- **Claves temporales:** todas las cuentas de una instalación nueva (administradores, guarda y residentes) deben cambiar la contraseña en su primer ingreso, y las credenciales del sistema publicado ya no aparecen en este README.
- **Restauración probada:** `backend/scripts/restaurar.js` carga un respaldo (el .json o el .zip del correo) en una base de prueba y compara tabla por tabla; una prueba automática verifica que el contenido restaurado es idéntico.
- **Actualizar con el teclado:** en la app de Windows, **F5** o **Ctrl+R** recargan los datos de la pantalla, como en un navegador; en el celular se desliza hacia abajo. Las **flechas arriba y abajo** (y **Re Pág / Av Pág**) desplazan la pantalla, como la barra de desplazamiento.
- **Tamaño de letra:** el botón **A+** de la barra superior (y del inicio de sesión) deja elegir letra pequeña, mediana, grande o muy grande para toda la app; se recuerda en el dispositivo.
- **Lista de revisión:** desde el Inicio, el administrador ve en un solo paso si todo está listo (servidor, celdas, residentes, ciclo, sorteo, guardas, tiempo excedido, deudas, respaldo y correo), con un botón «Arreglar» para cada punto pendiente.
- **Aviso de privacidad (Ley 1581 de 2012):** la primera vez que cada usuario (administrador, guarda o residente) inicia sesión debe aceptarlo para continuar; la fecha de aceptación queda guardada como prueba y en la auditoría. También se puede leer desde el inicio de sesión y desde *Ayuda*.
- **Accesibilidad:** ningún estado depende solo del color: cada uno tiene su ícono y su nombre (útil para personas daltónicas), además del modo claro u oscuro.
- **Hora de Colombia:** «hoy», la gráfica de los últimos 7 días, los filtros por fecha y los recordatorios se calculan con la hora de Colombia, aunque la base de datos trabaje en UTC.
- **Próximo sorteo en el Inicio:** si no hay ciclo activo, el panel dice cuándo es el próximo sorteo o qué falta hacer.
- **Celdas libres:** en el Inicio cuentan también las celdas asignadas cuyo carro salió, y al tocarlas se abre el mapa con esas celdas.
- **Tipo de residente en los reportes:** «Mi parqueadero» y el reporte de asignaciones muestran si es propietario o arrendatario.
- **Hora del sorteo configurable:** cada ciclo tiene fecha **y hora** de sorteo (antes siempre a las 8:00 a. m.). Si se cambian, los residentes reciben el aviso «Sorteo reprogramado».
- **Propietario o arrendatario:** cada residente se marca como uno u otro, con filtros en *Residentes*.
- **Ingreso anterior:** en el menú del perfil cada usuario ve su **ingreso anterior** (solo él lo ve); en *Usuarios* la **ficha de cada cuenta** (tocándola) muestra su **último ingreso**, que solo ve la administración, el filtro «Nunca han ingresado» muestra las cuentas sin uso, y los inicios de sesión quedan en *Auditoría*.
- **Notificaciones:** deslizar a la izquierda las marca como leídas y a la derecha las borra.
- **Respaldo automático por fecha:** se hace cuando pasan 24 horas desde el último (el plan gratuito de Render apaga el servidor sin uso); si el correo falla, la app muestra el motivo.
- **Control de acceso:** sugerencias de placas (con flechas ↑ ↓), destello verde o rojo, sonido de confirmación o rechazo, campanita propia para «Solo consultar placa» y contador de «Vehículos dentro ahora».
- **Deudas:** filtro «Con deuda», botón «Marcar al día» y alerta a la administración si un residente con celda entra en deuda.
- **Celdas:** se puede eliminar una celda con historial desde la app, con confirmación.

---

Autores: Ariadna Cardona Martínez, Julián Mauricio Montoya Rodríguez y Miguel Ángel Pinilla Báez.

Trabajo de grado · Ingeniería de Software · Universidad Manuela Beltrán, 2026.
