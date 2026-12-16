import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Reportes administrativos (RF08, UC-07) y exportación a PDF, Excel y CSV (RF19).
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  static const _types = {
    'ocupacion': 'Ocupación por celda',
    'ciclos': 'Cumplimiento de ciclos',
    'asignaciones': 'Historial de asignaciones',
    'movimientos': 'Entradas y salidas',
  };

  String _type = 'ocupacion';
  DateTime? _from;
  DateTime? _to;
  final _spot = TextEditingController();
  // Casa del residente (HU-015: historial por residente)
  final _house = TextEditingController();
  int _version = 0;

  Map<String, dynamic> get _query => {
        if (_from != null) 'from': isoDate(_from!),
        if (_to != null) 'to': isoDate(_to!),
        if (_spot.text.trim().isNotEmpty) 'spot': _spot.text.trim().toUpperCase(),
        if (_house.text.trim().isNotEmpty) 'house': _house.text.trim().toUpperCase(),
      };

  @override
  void dispose() {
    _spot.dispose();
    _house.dispose();
    super.dispose();
  }

  Future<void> _pick(bool from) async {
    final d = await showDatePicker(
      context: context,
      initialDate: (from ? _from : _to) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    setState(() {
      if (from) {
        _from = d;
      } else {
        _to = d;
      }
      _version++;
    });
  }

  static const _formats = {
    'pdf': ('PDF', 'Reporte en PDF'),
    'xlsx': ('Excel (.xlsx)', 'Reporte de Excel'),
    'csv': ('CSV', 'Archivo CSV (se abre con Excel)'),
  };

  Future<void> _export(String format) async {
    final bytes = await runAction(
        context, () => session.api.getBytes('/reports/$_type', query: {..._query, 'format': format}));
    if (bytes == null || !mounted) return;
    final name = 'reporte-$_type-${isoDate(DateTime.now())}.$format';
    File file;
    try {
      file = await AppFiles.save(name, bytes);
    } catch (e) {
      if (format == 'csv') {
        await Clipboard.setData(ClipboardData(text: utf8.decode(bytes, allowMalformed: true)));
        if (mounted) showSnack(context, 'No se pudo guardar el archivo; el CSV se copió al portapapeles.');
      } else if (mounted) {
        showSnack(context, 'No se pudo guardar el archivo en este dispositivo.');
      }
      return;
    }
    // Se abre de inmediato con el visor del dispositivo (PDF, Excel...)
    final opened = await AppFiles.open(file);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reporte exportado'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(opened
                ? '${_formats[format]!.$2} generado y abierto.'
                : '${_formats[format]!.$2} generado. No se encontró una aplicación para abrirlo: '
                    'puede compartirlo o instalar un visor de ${format == 'pdf' ? 'PDF' : 'hojas de cálculo'}.'),
            const SizedBox(height: 12),
            const Text('Guardado en:', style: TextStyle(fontWeight: FontWeight.bold)),
            SelectableText(file.path, style: const TextStyle(fontSize: 12)),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              final ok = await AppFiles.open(file);
              if (!ok && ctx.mounted) showSnack(ctx, 'No hay una aplicación para abrir este archivo.');
            },
            icon: const Icon(Icons.open_in_new),
            label: const Text('Abrir'),
          ),
          if (AppFiles.canShare)
            TextButton.icon(
              onPressed: () => AppFiles.share(file, text: 'Reporte del parqueadero comunitario'),
              icon: const Icon(Icons.share),
              label: const Text('Compartir'),
            ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Listo')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.of(context).size.width < 600;
    return Column(
      children: [
        PageHeader(
          title: 'Reportes',
          subtitle: 'Seleccione el tipo de reporte y los filtros',
          actions: [
            PopupMenuButton<String>(
              tooltip: 'Exportar reporte',
              onSelected: _export,
              itemBuilder: (_) => [
                for (final e in _formats.entries)
                  PopupMenuItem<String>(
                    value: e.key,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(e.key == 'pdf'
                          ? Icons.picture_as_pdf
                          : e.key == 'xlsx'
                              ? Icons.grid_on
                              : Icons.description_outlined),
                      title: Text(e.value.$1),
                    ),
                  ),
              ],
              child: IgnorePointer(
                child: FilledButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.download),
                  label: const Text('Exportar'),
                ),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                // En el celular el tipo de reporte ocupa todo el ancho
                width: narrow ? MediaQuery.of(context).size.width - 32 : 260,
                child: LabeledDropdown<String>(
                  label: 'Tipo de reporte',
                  value: _type,
                  items: _types,
                  onChanged: (v) => setState(() => _type = v),
                ),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(_from == null ? 'Desde' : 'Desde ${fmtDate(isoDate(_from!))}'),
                onPressed: () => _pick(true),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(_to == null ? 'Hasta' : 'Hasta ${fmtDate(isoDate(_to!))}'),
                onPressed: () => _pick(false),
              ),
              if (_type != 'ciclos')
                SizedBox(
                  width: narrow ? 120 : 140,
                  child: TextField(
                    controller: _spot,
                    decoration: inputDeco('Celda', hint: 'D25'),
                    onSubmitted: (_) => setState(() => _version++),
                  ),
                ),
              if (_type != 'ciclos')
                SizedBox(
                  width: narrow ? 120 : 140,
                  child: TextField(
                    controller: _house,
                    decoration: inputDeco('Casa', hint: '150'),
                    onSubmitted: (_) => setState(() => _version++),
                  ),
                ),
              TextButton(
                onPressed: () => setState(() {
                  _from = null;
                  _to = null;
                  _spot.clear();
                  _house.clear();
                  _version++;
                }),
                child: const Text('Limpiar filtros'),
              ),
              IconButton(
                  tooltip: 'Generar', onPressed: () => setState(() => _version++), icon: const Icon(Icons.refresh)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Loader<Map<String, dynamic>>(
            key: ValueKey('$_type#$_version#${_query.toString()}'),
            load: () async => asMap(await session.api.get('/reports/$_type', query: _query)),
            builder: (context, rep, reload) {
              final cols = asList(rep['columns']);
              final rows = asList(rep['rows']);
              if (rows.isEmpty) return const EmptyView(message: 'El reporte no tiene datos con estos filtros');
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Text('${asStr(rep['title'])} · ${rows.length} filas',
                        style: const TextStyle(color: AppColors.muted)),
                  ),
                  Expanded(
                    child: narrow
                        ? _cards(cols, rows)
                        : Card(
                      elevation: 0,
                      margin: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: SingleChildScrollView(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            columns: [
                              for (final c in cols)
                                DataColumn(
                                    label: Text(asStr(c['label']), style: const TextStyle(fontWeight: FontWeight.w700))),
                            ],
                            rows: [
                              for (final r in rows)
                                DataRow(cells: [
                                  for (final c in cols) DataCell(Text(_cell(asStr(c['key']), r[asStr(c['key'])]))),
                                ]),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  /// En el celular cada fila del reporte es una tarjeta: la primera columna como título
  /// y las demás como «Columna: valor», así no hay que desplazarse de lado.
  Widget _cards(List<Map<String, dynamic>> cols, List<Map<String, dynamic>> rows) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      itemCount: rows.length,
      itemBuilder: (_, i) => Builder(builder: (context) {
        final r = rows[i];
        final first = asStr(cols.first['key']);
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_cell(first, r[first]), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                for (final c in cols.skip(1))
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text.rich(TextSpan(children: [
                      TextSpan(
                          text: '${asStr(c['label'])}: ',
                          style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
                      TextSpan(text: _cell(asStr(c['key']), r[asStr(c['key'])])),
                    ])),
                  ),
              ],
            ),
          ),
        );
      }),
    );
  }

  String _cell(String key, dynamic v) {
    if (v == null) return '—';
    if (key.endsWith('_at') || key == 'last_movement') return fmtDateTime(v);
    if (key.endsWith('_date')) return fmtDate(v);
    if (key == 'ipa_score') return asDouble(v).toStringAsFixed(2);
    return v.toString();
  }
}
