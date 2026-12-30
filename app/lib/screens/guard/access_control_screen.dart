import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Control de acceso del guarda (UC-05, RF05/RF06): ingresa la placa, el sistema valida
/// si el residente tiene asignación vigente y registra la entrada o la salida.
class AccessControlScreen extends StatefulWidget {
  const AccessControlScreen({super.key});

  @override
  State<AccessControlScreen> createState() => _AccessControlScreenState();
}

class _AccessControlScreenState extends State<AccessControlScreen> {
  final _plate = TextEditingController();
  final _focus = FocusNode();
  Map<String, dynamic>? _check;
  Map<String, dynamic>? _last;
  bool _busy = false;
  // Hay sugerencias de placa a la vista (Enter elige la resaltada en lugar de consultar)
  bool _hasSuggestions = false;
  final _player = AudioPlayer();
  // Destello de toda la pantalla: verde si se autoriza, rojo si se rechaza
  Color _flashColor = AppColors.green;
  bool _flashOn = false;
  int _version = 0;

  @override
  void dispose() {
    _plate.dispose();
    _focus.dispose();
    _player.dispose();
    super.dispose();
  }

  String get _plateValue => normalizePlate(_plate.text);

  /// Sugerencias de placas registradas desde la tercera letra; si falla la consulta no se muestra nada.
  Future<Iterable<Map<String, dynamic>>> _suggestions(TextEditingValue value) async {
    final q = normalizePlate(value.text);
    _hasSuggestions = false;
    if (q.length < 3) return const [];
    try {
      final list = asList(await session.api.get('/vehicles', query: {'plate': q, 'limit': 6}));
      // Si el guarda ya escribió la placa completa y existe, no hace falta sugerir
      if (list.length == 1 && asStr(list.first['plate']) == q) return const [];
      _hasSuggestions = list.isNotEmpty;
      return list;
    } catch (_) {
      return const [];
    }
  }

  /// Aviso para el guarda cuando se rechaza un ingreso: vibración y sonido de alerta.
  /// El sonido es un archivo propio, así suena igual en el PC y en el celular.
  Future<void> _alertRejected() async {
    HapticFeedback.vibrate();
    _flash(AppColors.red);
    try {
      await _player.stop();
      await _player.play(AssetSource('sounds/ingreso_rechazado.wav'), volume: 1.0);
    } catch (_) {
      // Si el dispositivo no puede reproducir audio, queda al menos el sonido del sistema
      SystemSound.play(SystemSoundType.alert);
    }
  }

  /// Confirmación de un registro autorizado: destello verde y un sonido corto y suave.
  Future<void> _confirmAuthorized() async {
    _flash(AppColors.green);
    try {
      await _player.stop();
      await _player.play(AssetSource('sounds/ingreso_autorizado.wav'), volume: 0.8);
    } catch (_) {
      // Sin audio no pasa nada: queda el destello verde
    }
  }

  /// «Solo consultar placa»: destello azul y una campanita corta, distinta de la entrada y de la salida,
  /// para que el guarda sepa que solo consultó y no registró nada.
  Future<void> _soundLookup() async {
    _flash(AppColors.blueLight);
    try {
      await _player.stop();
      await _player.play(AssetSource('sounds/consulta_placa.wav'), volume: 0.7);
    } catch (_) {
      // Sin audio no pasa nada: queda el destello azul
    }
  }

  void _flash(Color color) {
    setState(() {
      _flashColor = color;
      _flashOn = true;
    });
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _flashOn = false);
    });
  }

  Future<void> _lookup() async {
    if (_plateValue.length < 5) {
      showSnack(context, 'Escriba una placa válida (ej. ABC123)', error: true);
      return;
    }
    setState(() => _busy = true);
    final r = await runAction(context, () => session.api.get('/movements/check/$_plateValue'));
    if (!mounted) return;
    if (r != null) _soundLookup();
    setState(() {
      _busy = false;
      _check = r == null ? null : asMap(r);
      _last = null;
    });
  }

  Future<void> _register(String type) async {
    if (_plateValue.length < 5) {
      showSnack(context, 'Escriba una placa válida (ej. ABC123)', error: true);
      return;
    }
    setState(() => _busy = true);
    final r = await runAction(context, () => session.api.post('/movements', {'plate': _plateValue, 'type': type}));
    if (!mounted) return;
    if (r != null) {
      if (asBool(asMap(r)['authorized'])) {
        _confirmAuthorized();
      } else {
        _alertRejected();
      }
    }
    setState(() {
      _busy = false;
      if (r != null) {
        _last = asMap(r);
        _check = null;
        _plate.clear();
        _version++;
      }
    });
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final panel = _controlPanel();
    final recent = _recentList();
    final content = wide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 5, child: SingleChildScrollView(child: panel)),
              Expanded(flex: 4, child: recent),
            ],
          )
        : ListView(children: [panel, SizedBox(height: 420, child: recent)]);
    return Stack(
      children: [
        content,
        // Destello de color sobre toda la pantalla; no bloquea los toques
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _flashOn ? 0.35 : 0,
              duration: const Duration(milliseconds: 250),
              child: ColoredBox(color: _flashColor),
            ),
          ),
        ),
      ],
    );
  }

  /// Cuántos vehículos hay dentro ahora (celdas ocupadas) y cuántas celdas quedan libres.
  Widget _insideCounter() {
    return Loader<Map<String, dynamic>>(
      load: () async => asMap(await session.api.get('/spots/summary')),
      reloadOn: const {'spots', 'movement'},
      builder: (context, s, reload) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.directions_car, color: AppColors.red),
                const SizedBox(width: 6),
                Text('Vehículos dentro ahora: ${asInt(s['occupied'])}',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ],
            ),
            Pill('Celdas libres: ${asInt(s['free'])}', color: AppColors.green),
          ],
        ),
      ),
    );
  }

  Widget _controlPanel() {
    final check = _check;
    final last = _last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHeader(title: 'Control de acceso', subtitle: 'Registre la entrada y salida de vehículos'),
        // En el celular el reloj va aquí; en pantallas anchas está en la barra superior, al lado del A+
        if (!isWide(context)) const _DigitalClock(),
        _insideCounter(),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Mientras el guarda escribe, se sugieren las placas registradas que coinciden
              RawAutocomplete<Map<String, dynamic>>(
                textEditingController: _plate,
                focusNode: _focus,
                displayStringForOption: (v) => asStr(v['plate']),
                optionsBuilder: _suggestions,
                onSelected: (v) {
                  _hasSuggestions = false;
                  _plate.text = asStr(v['plate']);
                  _lookup();
                },
                fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) => TextField(
                  controller: controller,
                  focusNode: focusNode,
                  autofocus: true,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9 -]')),
                    LengthLimitingTextInputFormatter(8),
                  ],
                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 4),
                  textAlign: TextAlign.center,
                  decoration: inputDeco('Placa del vehículo', hint: 'ABC123'),
                  // Con sugerencias a la vista, Enter elige la que está resaltada (flechas ↑ ↓)
                  onSubmitted: (_) {
                    if (_hasSuggestions) {
                      onFieldSubmitted();
                    } else {
                      _lookup();
                    }
                  },
                ),
                optionsViewBuilder: (context, onSelected, options) => Align(
                  alignment: Alignment.topLeft,
                  child: Material(
                    elevation: 6,
                    borderRadius: BorderRadius.circular(16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280, maxWidth: 420),
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        shrinkWrap: true,
                        itemCount: options.length,
                        itemBuilder: (context, i) {
                          final v = options.elementAt(i);
                          // Las flechas ↑ ↓ del teclado mueven la opción resaltada
                          final highlighted = AutocompleteHighlightedOption.of(context) == i;
                          if (highlighted) {
                            SchedulerBinding.instance.addPostFrameCallback((_) {
                              if (context.mounted) Scrollable.ensureVisible(context, alignment: 0.5);
                            });
                          }
                          return ListTile(
                            dense: true,
                            selected: highlighted,
                            selectedTileColor: AppColors.blue.withAlpha(30),
                            leading: PlateBadge(asStr(v['plate'])),
                            title: Text(asStr(v['resident_name']), overflow: TextOverflow.ellipsis),
                            subtitle: Text('Casa ${asStr(v['house'])}'
                                '${asStr(v['brand']).isEmpty ? '' : ' · ${asStr(v['brand'])} ${asStr(v['color'])}'}'),
                            onTap: () => onSelected(v),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 56,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                        onPressed: _busy ? null : () => _register('entrada'),
                        icon: const Icon(Icons.login),
                        label: const Text('ENTRADA', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 56,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Colors.black),
                        onPressed: _busy ? null : () => _register('salida'),
                        icon: const Icon(Icons.logout),
                        label: const Text('SALIDA', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _lookup,
                icon: const Icon(Icons.search),
                label: const Text('Solo consultar placa'),
              ),
              if (_busy) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
            ],
          ),
        ),
        if (last != null) _resultCard(last),
        if (check != null) _checkCard(check),
      ],
    );
  }

  Widget _resultCard(Map<String, dynamic> r) {
    final ok = asBool(r['authorized']);
    final resident = r['resident'] == null ? null : asMap(r['resident']);
    final movement = asMap(r['movement']);
    return Card(
      elevation: 0,
      color: ok ? AppColors.greenSoft : AppColors.redSoft,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: ok ? AppColors.green : AppColors.red, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(ok ? Icons.verified : Icons.gpp_bad, size: 56, color: ok ? AppColors.green : AppColors.red),
            const SizedBox(height: 8),
            PlateBadge(asStr(movement['plate']), big: true),
            const SizedBox(height: 10),
            // La tarjeta siempre es clara (verde o roja), así que el texto va oscuro también en modo oscuro
            Text(asStr(r['message']),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w700)),
            if (resident != null)
              Text('${asStr(resident['full_name'])} · Casa ${asStr(resident['house'])}',
                  style: const TextStyle(color: AppColors.muted)),
            // Hora exacta en que quedó registrado, la misma que guarda el servidor
            if (movement['recorded_at'] != null) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.schedule, size: 18, color: AppColors.text),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '${!ok ? 'Intento registrado' : asStr(movement['type']) == 'salida' ? 'Salida registrada' : 'Entrada registrada'}'
                      ' a las ${fmtClockOf(movement['recorded_at'])}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
            if (ok && r['spot_code'] != null && asStr(movement['type']) == 'entrada') ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                decoration: BoxDecoration(color: AppColors.green, borderRadius: BorderRadius.circular(999)),
                child: Text(asStr(r['spot_code']),
                    style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _checkCard(Map<String, dynamic> c) {
    final v = c['vehicle'] == null ? null : asMap(c['vehicle']);
    final a = c['assignment'] == null ? null : asMap(c['assignment']);
    final canEnter = asBool(c['can_enter']);
    return SectionCard(
      title: 'Consulta de placa',
      child: v == null
          ? Row(
              children: [
                PlateBadge(asStr(c['plate'])),
                const SizedBox(width: 10),
                const Expanded(child: Text('Vehículo NO registrado en el conjunto.')),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  PlateBadge(asStr(v['plate'])),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text([asStr(v['brand']), asStr(v['model']), asStr(v['color'])]
                        .where((e) => e.isNotEmpty)
                        .join(' ')),
                  ),
                ]),
                const SizedBox(height: 8),
                Text('${asStr(v['full_name'])} · Casa ${asStr(v['house'])}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  a == null
                      ? const Pill('Sin parqueadero en el ciclo actual', color: AppColors.red)
                      : Pill('Celda ${asStr(a['spot_code'])} hasta ${fmtDate(a['end_date'])}', color: AppColors.green),
                  if (asBool(c['inside'])) const Pill('Está dentro del conjunto', color: AppColors.amber),
                  // Otro vehículo de la misma casa ya está en la celda
                  if (a != null && !asBool(c['inside']) && asBool(a['is_occupied']))
                    const Pill('Celda ocupada por otro vehículo de la casa', color: AppColors.red),
                  if (canEnter) const Pill('Puede ingresar', color: AppColors.green),
                ]),
              ],
            ),
    );
  }

  Widget _recentList() {
    return Loader<List<Map<String, dynamic>>>(
      key: ValueKey(_version),
      load: () async => asList(await session.api.get('/movements', query: {'limit': 30})),
      reloadOn: const {'movement'},
      builder: (context, list, reload) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text('Movimientos recientes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          Expanded(
            child: list.isEmpty
                ? const EmptyView(message: 'Aún no hay movimientos. Escriba una placa y toque ENTRADA para registrar el primero.')
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (context, i) => movementTile(list[i]),
                  ),
          ),
        ],
      ),
    );
  }
}

Widget movementTile(Map<String, dynamic> m) {
  final ok = asBool(m['authorized']);
  final entry = asStr(m['type']) == 'entrada';
  return ListTile(
    dense: true,
    leading: CircleAvatar(
      backgroundColor: ok ? (entry ? AppColors.greenSoft : AppColors.greySoft) : AppColors.redSoft,
      child: Icon(entry ? Icons.login : Icons.logout, color: ok ? (entry ? AppColors.green : AppColors.text) : AppColors.red),
    ),
    title: Row(children: [
      PlateBadge(asStr(m['plate'])),
      const SizedBox(width: 8),
      Flexible(
        child: Text(asStr(m['resident_name'], ok ? '' : 'No registrado'), overflow: TextOverflow.ellipsis),
      ),
    ]),
    subtitle: Text(ok
        ? '${entry ? 'Entrada' : 'Salida'}${m['spot_code'] != null ? ' · celda ${asStr(m['spot_code'])}' : ''}'
            '${m['source'] == 'lector' ? ' · lector automático' : ''}'
        : 'Rechazado: ${asStr(m['reason'])}'),
    trailing: Text(fmtDateTime(m['recorded_at']), style: const TextStyle(fontSize: 12)),
  );
}

/// Reloj digital grande con segundos y la fecha, para que el guarda tenga la hora siempre a la vista.
/// Se actualiza solo él cada segundo, sin recargar el resto de la pantalla.
class _DigitalClock extends StatefulWidget {
  const _DigitalClock();

  @override
  State<_DigitalClock> createState() => _DigitalClockState();
}

class _DigitalClockState extends State<_DigitalClock> {
  DateTime _now = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Arranca justo al cambiar de segundo para que no se vea desfasado
    _timer = Timer(Duration(milliseconds: 1000 - _now.millisecond), () {
      _tick();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    });
  }

  void _tick() {
    if (mounted) setState(() => _now = DateTime.now());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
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
                    fmtClock(_now),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Text(
                  fmtLongDate(_now.toIso8601String()),
                  style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

