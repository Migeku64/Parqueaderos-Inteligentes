import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';

/// Hora actual que se actualiza cada segundo (empieza justo al cambiar de segundo para no verse desfasada).
/// Lo usan los dos relojes: el de la barra superior y el de Control de acceso en el celular.
mixin _Ticking<T extends StatefulWidget> on State<T> {
  DateTime now = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(Duration(milliseconds: 1000 - now.millisecond), () {
      _tick();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    });
  }

  void _tick() {
    if (mounted) setState(() => now = DateTime.now());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

const _digits = [FontFeature.tabularFigures()];

/// Reloj de la barra superior, al lado del A+: hora con segundos y la fecha corta debajo.
/// Al tocarlo se abre el calendario, donde también se elige el formato de 12 o 24 horas.
/// Con [onlyTime] (pantalla de inicio de sesión) muestra solo la hora, sin fecha ni calendario.
class AppBarClock extends StatefulWidget {
  const AppBarClock({super.key, this.onlyTime = false});

  final bool onlyTime;

  @override
  State<AppBarClock> createState() => _AppBarClockState();
}

class _AppBarClockState extends State<AppBarClock> with _Ticking<AppBarClock> {
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: clockFormat,
      builder: (context, h24, _) {
        if (widget.onlyTime) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.schedule, size: 22, color: Colors.white70),
                const SizedBox(width: 8),
                Text(
                  fmtClock(now, h24: h24),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    fontFeatures: _digits,
                  ),
                ),
              ],
            ),
          );
        }
        return Tooltip(
        message: '${fmtLongDate(now.toIso8601String())}\nToque para ver el calendario',
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => showClockCalendar(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.calendar_month, size: 22, color: Colors.white70),
                const SizedBox(width: 8),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fmtClock(now, h24: h24),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        fontFeatures: _digits,
                      ),
                    ),
                    Text(
                      fmtDate(now.toIso8601String()),
                      style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      },
    );
  }
}

/// Reloj grande de Control de acceso para el celular (donde no cabe en la barra superior).
/// Al tocarlo también se abre el calendario.
class BannerClock extends StatefulWidget {
  const BannerClock({super.key});

  @override
  State<BannerClock> createState() => _BannerClockState();
}

class _BannerClockState extends State<BannerClock> with _Ticking<BannerClock> {
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: clockFormat,
      builder: (context, h24, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.card),
            onTap: () => showClockCalendar(context),
            child: Ink(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [AppColors.navy, AppColors.blue]),
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: Row(
                children: [
                  const Icon(Icons.schedule, color: Colors.white70, size: 34),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            fmtClock(now, h24: h24),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 34,
                              fontWeight: FontWeight.w900,
                              fontFeatures: _digits,
                            ),
                          ),
                        ),
                        Text(
                          fmtLongDate(now.toIso8601String()),
                          style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.calendar_month, color: Colors.white70),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Calendario del mes con el día de hoy marcado, y el interruptor para ver la hora en formato de 24 horas.
/// El calendario es solo de consulta: tocar otro día no cambia nada en la app.
Future<void> showClockCalendar(BuildContext context) {
  final today = DateTime.now();
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(fmtLongDate(today.toIso8601String())),
      contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 330,
                child: CalendarDatePicker(
                  initialDate: today,
                  currentDate: today,
                  firstDate: DateTime(today.year - 5),
                  lastDate: DateTime(today.year + 5, 12, 31),
                  onDateChanged: (_) {},
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: clockFormat,
                builder: (context, h24, _) => SwitchListTile(
                  title: const Text('Formato de 24 horas'),
                  subtitle: Text(h24 ? 'Ejemplo: 20:05:32' : 'Ejemplo: 8:05:32 p. m.'),
                  value: h24,
                  onChanged: clockFormat.set,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
    ),
  );
}
