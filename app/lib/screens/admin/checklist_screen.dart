import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/navigation.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Color de cada estado de la lista: listo, por revisar o falta.
Color checklistColor(String status) => switch (status) {
      'ok' => AppColors.green,
      'revisar' => AppColors.amber,
      _ => AppColors.red,
    };

IconData checklistIcon(String status) => switch (status) {
      'ok' => Icons.check,
      'revisar' => Icons.priority_high,
      _ => Icons.close,
    };

/// Título del resumen según lo que falte.
String checklistTitle(int falta, int revisar) =>
    falta > 0 ? 'Faltan cosas por hacer' : (revisar > 0 ? 'Hay cosas por revisar' : 'Todo listo');

/// Frase con lo que hay que hacer.
String checklistSubtitle(int falta, int revisar) {
  if (falta > 0) {
    return falta == 1
        ? 'Arregle el punto en rojo para que el parqueadero funcione bien.'
        : 'Arregle los $falta puntos en rojo para que el parqueadero funcione bien.';
  }
  if (revisar > 0) {
    return revisar == 1 ? 'Revise el punto en amarillo.' : 'Revise los $revisar puntos en amarillo.';
  }
  return 'Todo está funcionando correctamente.';
}

/// Tiempo de respuesta del servidor en segundos con coma: 320 ms -> '0,3 s'.
String serverSeconds(int ms) => '${(ms / 1000).toStringAsFixed(1).replaceAll('.', ',')} s';

/// Lista de revisión: en una sola pantalla dice si todo está listo para operar
/// (servidor, celdas, residentes, ciclo, sorteo, guardas, deudas, respaldo y correo).
class ChecklistScreen extends StatefulWidget {
  const ChecklistScreen({super.key});

  @override
  State<ChecklistScreen> createState() => _ChecklistScreenState();
}

class _ChecklistScreenState extends State<ChecklistScreen> {
  int _version = 0;

  Future<Map<String, dynamic>> _load() async {
    final sw = Stopwatch()..start();
    final d = asMap(await session.api.get('/checklist'));
    sw.stop();
    return {...d, 'elapsed_ms': sw.elapsedMilliseconds};
  }

  void _fix(String section) {
    Navigator.of(context).pop();
    goToSection(section);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lista de revisión'),
        actions: [
          IconButton(
            tooltip: 'Revisar de nuevo',
            onPressed: () => setState(() => _version++),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Loader<Map<String, dynamic>>(
        key: ValueKey(_version),
        load: _load,
        builder: (context, d, reload) {
          final items = asList(d['items']);
          final ok = asInt(d['ok']);
          final revisar = asInt(d['revisar']);
          final falta = asInt(d['falta']);
          final ms = asInt(d['elapsed_ms']);
          final wide = MediaQuery.of(context).size.width >= 700;
          // Los puntos que faltan van primero, luego los de revisar y al final los listos
          const order = {'falta': 0, 'revisar': 1, 'ok': 2};
          final sorted = [...items]
            ..sort((a, b) => (order[asStr(a['status'])] ?? 0).compareTo(order[asStr(b['status'])] ?? 0));

          return RefreshIndicator(
            onRefresh: reload,
            child: MaxWidth(
              width: 900,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24, top: 8),
                children: [
                  _Summary(ok: ok, revisar: revisar, falta: falta, total: items.length, ms: ms),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: StatCard(
                            label: 'Listos',
                            value: '$ok',
                            icon: Icons.check_circle,
                            color: AppColors.green,
                            compact: !wide,
                          ),
                        ),
                        Expanded(
                          child: StatCard(
                            label: 'Por revisar',
                            value: '$revisar',
                            icon: Icons.error_outline,
                            color: AppColors.amber,
                            compact: !wide,
                          ),
                        ),
                        Expanded(
                          child: StatCard(
                            label: 'Faltan',
                            value: '$falta',
                            icon: Icons.cancel_outlined,
                            color: AppColors.red,
                            compact: !wide,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final item in sorted) _ItemCard(item: item, onFix: _fix),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.ok, required this.revisar, required this.falta, required this.total, required this.ms});

  final int ok;
  final int revisar;
  final int falta;
  final int total;
  final int ms;

  @override
  Widget build(BuildContext context) {
    final color = falta > 0 ? AppColors.red : (revisar > 0 ? AppColors.amber : AppColors.green);
    final server = ms > 5000
        ? 'El servidor estaba dormido y despertó en ${serverSeconds(ms)}.'
        : 'El servidor está despierto: respondió en ${serverSeconds(ms)}.';
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        gradient: LinearGradient(colors: [AppColors.navy, color]),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            height: 96,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: total == 0 ? 0 : ok / total,
                  strokeWidth: 10,
                  color: Colors.white,
                  backgroundColor: Colors.white.withAlpha(60),
                ),
                Center(
                  child: Text(
                    '$ok/$total',
                    style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  checklistTitle(falta, revisar),
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(checklistSubtitle(falta, revisar), style: const TextStyle(color: Colors.white)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.cloud_done_outlined, color: Colors.white, size: 18),
                    const SizedBox(width: 6),
                    Expanded(child: Text(server, style: const TextStyle(color: Colors.white))),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.onFix});

  final Map<String, dynamic> item;
  final void Function(String section) onFix;

  @override
  Widget build(BuildContext context) {
    final status = asStr(item['status']);
    final color = checklistColor(status);
    final section = asStr(item['section']);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: color.withAlpha(40),
              child: Icon(checklistIcon(status), color: color),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(asStr(item['title']), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(asStr(item['detail']), style: const TextStyle(color: AppColors.muted)),
                ],
              ),
            ),
            if (status != 'ok' && section.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: FilledButton.tonal(onPressed: () => onFix(section), child: const Text('Arreglar')),
              ),
          ],
        ),
      ),
    );
  }
}
