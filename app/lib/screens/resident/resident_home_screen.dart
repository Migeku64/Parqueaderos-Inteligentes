import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/navigation.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

Future<Map<String, dynamic>> loadMySummary() async => asMap(await session.api.get('/me/summary'));

/// Pantalla principal del residente (mockup "Menú principal").
class ResidentHomeScreen extends StatelessWidget {
  const ResidentHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Loader<Map<String, dynamic>>(
      load: loadMySummary,
      reloadOn: const {'assignments', 'notification'},
      builder: (context, d, reload) {
        final r = asMap(d['resident']);
        final vehicles = asList(d['vehicles']);
        final current = d['current_assignment'] == null ? null : asMap(d['current_assignment']);
        final turn = asStr(d['turn_status'], 'INACTIVO');
        final priority = d['priority'] == null ? null : asMap(d['priority']);
        final left = countdown(d['next_draw_date']);
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              MaxWidth(
                width: 640,
                child: Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: AppColors.blue, borderRadius: BorderRadius.circular(28)),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const BrandLogo(size: 56),
                          const Spacer(),
                          Text('RESIDENTE',
                              style: TextStyle(
                                  color: Colors.white.withAlpha(230), fontWeight: FontWeight.w900, fontSize: 18)),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        asStr(r['full_name']).toUpperCase(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 16),
                      _row('ESTADO', asStr(r['status']) == 'activo' ? 'RESIDENTE' : 'INACTIVO'),
                      _row('CASA', asStr(r['house'])),
                      _row('TIPO', asStr(r['resident_type']) == 'arrendatario' ? 'ARRENDATARIO' : 'PROPIETARIO'),
                      _row('TURNO', turn,
                          valueColor: turn == 'ACTIVO'
                              ? AppColors.green
                              : turn == 'PRÓXIMO'
                                  ? AppColors.amber
                                  : null),
                      if (current != null) _row('CELDA', asStr(current['spot_code']), valueColor: AppColors.green),
                      if (asDouble(r['debt']) > 0)
                        _row('DEUDA', fmtMoney(r['debt']), valueColor: AppColors.redSoft),
                    ],
                  ),
                ),
              ),
              MaxWidth(
                width: 640,
                child: SectionCard(
                  title: 'AUTOMÓVIL',
                  child: vehicles.isEmpty
                      ? const Text('No tiene vehículos registrados. Acérquese a la administración para registrarlo; '
                          'sin vehículo no puede participar en el sorteo.')
                      : Column(
                          children: [
                            for (final v in vehicles)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: Row(
                                  children: [
                                    Icon(asStr(v['type']) == 'moto' ? Icons.two_wheeler : Icons.directions_car_filled,
                                        size: 56, color: AppColors.red),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            [asStr(v['brand']), asStr(v['model'])].where((e) => e.isNotEmpty).join(' ').isEmpty
                                                ? asStr(v['type']).toUpperCase()
                                                : [asStr(v['brand']), asStr(v['model'])]
                                                    .where((e) => e.isNotEmpty)
                                                    .join(' '),
                                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                          ),
                                          const SizedBox(height: 6),
                                          PlateBadge(asStr(v['plate'])),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
              ),
              // Próximo sorteo: cuánto falta y con qué prioridad participa
              if (d['next_draw_date'] != null)
                MaxWidth(
                  width: 640,
                  child: SectionCard(
                    title: 'Próximo sorteo',
                    onTap: () => goToSection('Sorteos'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.event, color: AppColors.blue),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${fmtLongDate(d['next_draw_date'])}'
                                '${asBool(d['next_draw_auto']) ? ' a las ${fmtHour(d['next_draw_time'])}' : ''}'
                                '${left == null ? '' : ' · $left'}',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        if (priority != null) ...[
                          const SizedBox(height: 8),
                          Text(asBool(priority['eligible'])
                              ? 'Participa con un IPA de ${asDouble(priority['ipa']).toStringAsFixed(2)}. '
                                  'En Sorteos puede ver por qué tiene ese puntaje.'
                              : 'Por ahora no participa. En Sorteos puede ver el motivo.'),
                        ],
                      ],
                    ),
                  ),
                ),
              if (current != null)
                MaxWidth(
                  width: 640,
                  child: SectionCard(
                    title: 'Mi parqueadero',
                    onTap: () => goToSection('Disponibilidad'),
                    child: _assignmentLeft(context, current),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Cuánto le queda a la celda asignada, al estilo de un límite de tiempo:
  /// «Su celda D05 vence el 13/04/2027 · Le quedan 106 días». En la última semana se ve en ámbar.
  Widget _assignmentLeft(BuildContext context, Map<String, dynamic> current) {
    final end = current['end_date'];
    final days = daysUntil(end);
    final soon = days != null && days <= 7;
    final accent = soon ? AppColors.amber : AppColors.blueLight;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.timer_outlined, size: 40, color: accent),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Su celda ${asStr(current['spot_code'])} vence el ${fmtDate(end)}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(daysLeft(end) ?? 'Su asignación ya terminó',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: soon ? AppColors.amber : null)),
              const SizedBox(height: 6),
              Text('Aplica en el ${asStr(current['cycle_name'])}. '
                  'La app le avisará 7 días antes de que termine el ciclo.',
                  style: TextStyle(color: muted)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(String label, String value, {Color? valueColor}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox(
              width: 90,
              child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                alignment: Alignment.center,
                color: valueColor ?? const Color(0xFFDADADA),
                child: Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Colors.black)),
              ),
            ),
          ],
        ),
      );
}
