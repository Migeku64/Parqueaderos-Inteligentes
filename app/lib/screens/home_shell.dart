import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/navigation.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/password.dart';
import 'admin/audit_screen.dart';
import 'admin/cycles_screen.dart';
import 'admin/dashboard_screen.dart';
import 'admin/reports_screen.dart';
import 'admin/residents_screen.dart';
import 'admin/users_screen.dart';
import 'guard/access_control_screen.dart';
import 'resident/help_screen.dart';
import 'resident/resident_home_screen.dart';
import 'resident/resident_draws_screen.dart';
import 'shared/movements_screen.dart';
import 'shared/notifications_screen.dart';
import 'shared/spots_map_screen.dart';

class _Dest {
  const _Dest(this.label, this.icon, this.builder);

  final String label;
  final IconData icon;
  final Widget Function() builder;
}

/// Navegación principal según el rol (Administrador, Guarda, Residente).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  late final List<_Dest> _dests;

  /// Filtro con el que se abre la sección actual cuando se llega desde el panel
  String? _navFilter;

  /// Secciones visitadas, para que el botón Atrás vuelva a la anterior (como un navegador)
  final List<(int, String?)> _history = [];
  final _scaffold = GlobalKey<ScaffoldState>();
  DateTime? _lastBack;

  @override
  void initState() {
    super.initState();
    final user = session.user!;
    if (user.isAdmin) {
      _dests = [
        _Dest('Inicio', Icons.dashboard_outlined, () => const DashboardScreen()),
        _Dest('Mapa', Icons.grid_view, () => SpotsMapScreen(initialFilter: _navFilter)),
        _Dest('Residentes', Icons.people_outline, () => const ResidentsScreen()),
        _Dest('Ciclos y sorteos', Icons.casino_outlined, () => const CyclesScreen()),
        _Dest('Control de acceso', Icons.qr_code_scanner, () => const AccessControlScreen()),
        _Dest('Movimientos', Icons.swap_vert, () => MovementsScreen(initialFilter: _navFilter)),
        _Dest('Reportes', Icons.bar_chart, () => const ReportsScreen()),
        _Dest('Usuarios', Icons.manage_accounts_outlined, () => const UsersScreen()),
        _Dest('Auditoría y respaldos', Icons.history, () => const AuditScreen()),
      ];
    } else if (user.isGuard) {
      _dests = [
        _Dest('Control de acceso', Icons.qr_code_scanner, () => const AccessControlScreen()),
        _Dest('Mapa', Icons.grid_view, () => const SpotsMapScreen()),
        _Dest('Movimientos', Icons.swap_vert, () => const MovementsScreen()),
      ];
    } else {
      _dests = [
        _Dest('Mi parqueadero', Icons.home_outlined, () => const ResidentHomeScreen()),
        _Dest('Sorteos', Icons.casino_outlined, () => const ResidentDrawsScreen()),
        _Dest('Disponibilidad', Icons.grid_view, () => const SpotsMapScreen()),
        _Dest('Ayuda', Icons.help_outline, () => const HelpScreen()),
      ];
    }
    shellNav.addListener(_onNav);
    if (user.mustChangePassword) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showChangePasswordDialog(context, forced: true);
      });
    }
  }

  @override
  void dispose() {
    shellNav.removeListener(_onNav);
    super.dispose();
  }

  void _go(int i) => _open(i, null);

  /// Cambia de sección y recuerda la anterior en el historial
  void _open(int i, String? filter) {
    if (i == _index && filter == _navFilter) return;
    setState(() {
      _history.add((_index, _navFilter));
      if (_history.length > 30) _history.removeAt(0);
      _index = i;
      _navFilter = filter;
    });
  }

  /// Botón Atrás del celular:
  /// 1. cierra el menú si está abierto; 2. vuelve a la sección anterior;
  /// 3. desde otra sección vuelve a la primera; 4. en la primera hay que
  ///    presionar Atrás dos veces para salir.
  void _back() {
    final sc = _scaffold.currentState;
    if (sc != null && sc.isDrawerOpen) {
      sc.closeDrawer();
      return;
    }
    if (_history.isNotEmpty) {
      final (i, f) = _history.removeLast();
      setState(() {
        _index = i;
        _navFilter = f;
      });
      return;
    }
    if (_index != 0) {
      setState(() {
        _index = 0;
        _navFilter = null;
      });
      return;
    }
    {
      final now = DateTime.now();
      if (_lastBack != null && now.difference(_lastBack!) < const Duration(seconds: 2)) {
        SystemNavigator.pop();
      } else {
        _lastBack = now;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(
              content: Text('Presione atrás otra vez para salir'), duration: Duration(seconds: 2)));
      }
    }
  }

  /// Atiende los pedidos de navegación (por ejemplo, al tocar una tarjeta del panel)
  void _onNav() {
    final req = shellNav.value;
    if (req == null) return;
    shellNav.value = null;
    final i = _dests.indexWhere((d) => d.label == req.section);
    if (i < 0 || !mounted) return;
    _open(i, req.filter);
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final user = session.user!;
    final dest = _dests[_index];
    final useDrawer = !wide && _dests.length > 5;

    final body = KeyedSubtree(key: ValueKey('$_index-$_navFilter'), child: dest.builder());

    final scaffold = Scaffold(
      key: _scaffold,
      appBar: AppBar(
        foregroundColor: Colors.white,
        titleSpacing: wide ? 16 : 0,
        title: Row(
          children: [
            if (wide) ...[
              const BrandLogo(size: 36),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                wide ? 'Nueva Castilla Etapa 3 Parking' : dest.label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        actions: [
          // Reloj al lado del A+ (en pantallas anchas: computador y web; en el celular no cabe y va en Control de acceso)
          if (isWide(context)) const _AppBarClock(),
          const FontSizeButton(),
          const ThemeToggleButton(),
          ListenableBuilder(
            listenable: session,
            builder: (context, _) => IconButton(
              tooltip: 'Notificaciones',
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
                session.refreshUnread();
              },
              icon: Badge(
                isLabelVisible: session.unreadNotifications > 0,
                label: Text('${session.unreadNotifications}'),
                child: const Icon(Icons.notifications_outlined),
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Cuenta',
            icon: const Icon(Icons.account_circle),
            onSelected: (v) async {
              if (v == 'password') showChangePasswordDialog(context);
              if (v == 'logout' &&
                  await confirm(context, 'Cerrar sesión', '¿Desea salir de la aplicación?', ok: 'Salir')) {
                session.logout();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem<String>(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user.displayName,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${roleLabel(user.role)} · ${user.username}',
                        style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                    const SizedBox(height: 4),
                    Text(previousLogin(user.previousLoginAt),
                        style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'password', child: Text('Cambiar contraseña')),
              const PopupMenuItem(value: 'logout', child: Text('Cerrar sesión')),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      drawer: useDrawer
          ? NavigationDrawer(
              selectedIndex: _index,
              onDestinationSelected: (i) {
                Navigator.pop(context);
                _go(i);
              },
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
                  child: Row(
                    children: [
                      const BrandLogo(size: 48),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(user.displayName,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                                overflow: TextOverflow.ellipsis),
                            Text(roleLabel(user.role), style: const TextStyle(color: AppColors.muted)),
                            Text(previousLogin(user.previousLoginAt),
                                style: const TextStyle(fontSize: 12, color: AppColors.muted),
                                overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                for (final d in _dests) NavigationDrawerDestination(icon: Icon(d.icon), label: Text(d.label)),
              ],
            )
          : null,
      body: wide
          ? Row(
              children: [
                _SideMenu(
                  dests: _dests,
                  selected: _index,
                  extended: MediaQuery.of(context).size.width >= 1200,
                  onSelect: _go,
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: (!wide && !useDrawer)
          ? NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: _go,
              destinations: [
                for (final d in _dests) NavigationDestination(icon: Icon(d.icon), label: d.label),
              ],
            )
          : null,
    );

    // Botón Atrás del celular: la app lo maneja en vez de cerrarse de una vez.
    // (Inicio y Recientes los controla el sistema del teléfono; en el PC no aplica.)
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: scaffold,
    );
  }
}

/// Menú lateral (pantallas anchas): cada opción cambia de color al pasar el cursor
/// y la opción activa se resalta con una píldora de color.
class _SideMenu extends StatelessWidget {
  const _SideMenu({required this.dests, required this.selected, required this.extended, required this.onSelect});

  final List<_Dest> dests;
  final int selected;
  final bool extended;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: extended ? 260 : 104,
      color: Theme.of(context).colorScheme.surface,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          for (var i = 0; i < dests.length; i++)
            _SideItem(
              dest: dests[i],
              selected: i == selected,
              extended: extended,
              onTap: () => onSelect(i),
            ),
        ],
      ),
    );
  }
}

class _SideItem extends StatefulWidget {
  const _SideItem({required this.dest, required this.selected, required this.extended, required this.onTap});

  final _Dest dest;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;

  @override
  State<_SideItem> createState() => _SideItemState();
}

class _SideItemState extends State<_SideItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sel = widget.selected;
    final bg = sel
        ? cs.primary
        : _hover
            ? cs.primary.withAlpha(36)
            : Colors.transparent;
    final fg = sel
        ? cs.onPrimary
        : _hover
            ? cs.primary
            : cs.onSurfaceVariant;
    final weight = sel || _hover ? FontWeight.w700 : FontWeight.w500;
    const duration = Duration(milliseconds: 180);

    final icon = AnimatedScale(
      scale: _hover && !sel ? 1.12 : 1,
      duration: duration,
      child: Icon(widget.dest.icon, color: fg),
    );
    final Widget content = widget.extended
        ? Row(
            children: [
              icon,
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  widget.dest.label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: fg, fontWeight: weight),
                ),
              ),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(height: 4),
              Text(
                widget.dest.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: fg, fontWeight: weight, fontSize: 11),
              ),
            ],
          );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(widget.extended ? 999 : 22),
          boxShadow: sel
              ? [BoxShadow(color: cs.primary.withAlpha(70), blurRadius: 12, offset: const Offset(0, 4))]
              : const [],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(widget.extended ? 999 : 22),
            hoverColor: Colors.transparent,
            splashColor: cs.primary.withAlpha(50),
            onHover: (h) => setState(() => _hover = h),
            onTap: widget.onTap,
            child: AnimatedPadding(
              duration: duration,
              curve: Curves.easeOut,
              padding: widget.extended
                  ? EdgeInsets.fromLTRB(_hover && !sel ? 24 : 18, 13, 16, 13)
                  : const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showChangePasswordDialog(BuildContext context, {bool forced = false}) async {
  final current = TextEditingController();
  final next = TextEditingController();
  final repeat = TextEditingController();
  String? error;
  bool busy = false;
  // Ojo para ver u ocultar cada contraseña
  bool show1 = false, show2 = false, show3 = false;
  Widget eye(bool shown, VoidCallback toggle) => IconButton(
        tooltip: shown ? 'Ocultar contraseña' : 'Ver contraseña',
        icon: Icon(shown ? Icons.visibility_off : Icons.visibility),
        onPressed: toggle,
      );
  await showDialog<void>(
    context: context,
    barrierDismissible: !forced,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          scrollable: true,
          title: Text(forced ? 'Cambie su contraseña temporal' : 'Cambiar contraseña'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (forced)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text('Por seguridad, defina una contraseña personal antes de continuar.'),
                  ),
                TextField(
                    controller: current,
                    obscureText: !show1,
                    decoration: inputDeco('Contraseña actual')
                        .copyWith(suffixIcon: eye(show1, () => setState(() => show1 = !show1)))),
                const SizedBox(height: 10),
                TextField(
                    controller: next,
                    obscureText: !show2,
                    onChanged: (_) => setState(() {}),
                    decoration: inputDeco('Nueva contraseña')
                        .copyWith(suffixIcon: eye(show2, () => setState(() => show2 = !show2)))),
                const SizedBox(height: 8),
                // Débil, media o segura, con los requisitos que faltan
                PasswordStrengthMeter(password: next.text),
                const SizedBox(height: 10),
                TextField(
                    controller: repeat,
                    obscureText: !show3,
                    decoration: inputDeco('Repetir nueva contraseña')
                        .copyWith(suffixIcon: eye(show3, () => setState(() => show3 = !show3)))),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(error!, style: const TextStyle(color: AppColors.red)),
                  ),
              ],
            ),
          ),
          actions: [
            if (!forced) TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            if (forced) TextButton(onPressed: () {
              Navigator.pop(ctx);
              session.logout();
            }, child: const Text('Salir')),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (!isStrongPassword(next.text)) {
                        setState(() => error = 'La nueva contraseña todavía no es segura: cumpla todos los requisitos');
                        return;
                      }
                      if (next.text != repeat.text) {
                        setState(() => error = 'Las contraseñas no coinciden');
                        return;
                      }
                      setState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await session.api.post('/auth/change-password', {
                          'current_password': current.text,
                          'new_password': next.text,
                        });
                        session.user?.mustChangePassword = false;
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) showSnack(context, 'Contraseña actualizada');
                      } catch (e) {
                        setState(() {
                          busy = false;
                          error = e.toString();
                        });
                      }
                    },
              child: const Text('Guardar'),
            ),
          ],
        ),
      );
    },
  );
}

/// Reloj digital de la barra superior, al lado del A+: hora con segundos y la fecha corta debajo.
/// Se actualiza solo él cada segundo; al pasar el cursor muestra la fecha completa.
class _AppBarClock extends StatefulWidget {
  const _AppBarClock();

  @override
  State<_AppBarClock> createState() => _AppBarClockState();
}

class _AppBarClockState extends State<_AppBarClock> {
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
    return Tooltip(
      message: fmtLongDate(_now.toIso8601String()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.schedule, size: 22, color: Colors.white70),
            const SizedBox(width: 8),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fmtClock(_now),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  fmtDate(_now.toIso8601String()),
                  style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

