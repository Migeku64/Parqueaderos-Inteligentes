# Sorteo e IPA

## Fórmula

**IPA = (Te + Pa + Hn) / (Cu + 1)**

| Letra | Significado | Rango |
|---|---|---|
| Te | Meses de espera desde su último uso (o desde su registro) | 0 a 24 |
| Pa | Puntaje administrativo | 0 a 5 |
| Hn | De los últimos 6 ciclos, en cuántos no tuvo parqueadero | 0 a 6 |
| Cu | Ciclos en los que ya usó el parqueadero | 0 en adelante |

**Ejemplo:** Te = 12, Pa = 2, Hn = 4 y Cu = 1 → IPA = (12 + 2 + 4) / (1 + 1) = 9.

## Requisitos para participar

Residente activo, al día con la administración (deuda en cero), con vehículo registrado, que no haya usado el
parqueadero en el ciclo anterior y con la cuenta sin bloquear. Las celdas para personas con discapacidad se asignan
primero a quienes las requieren.

## Modos

- **Ponderado:** rifa con probabilidad proporcional a IPA + 1 (el modo usado).
- **Por prioridad:** en orden de IPA, empates al azar.

## Sorteo automático

Cada ciclo tiene fecha y hora de sorteo (por defecto 8:00 a. m., hora de Colombia). Si se activa el sorteo
automático, el servidor lo hace a esa hora; revisa cada minuto. Si la fecha o la hora cambian, los residentes reciben
el aviso «Sorteo reprogramado». El administrador también puede simular y confirmar el sorteo a mano.
Código: `backend/src/services/draw.js` y `drawRunner.js`.
