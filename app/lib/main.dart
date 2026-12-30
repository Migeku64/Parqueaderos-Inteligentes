import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/session.dart';
import 'core/theme.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'widgets/common.dart';
import 'widgets/privacy.dart';
import 'widgets/splash.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await themeController.load();
  await fontController.load();
  await clockFormat.load();
  // F5 o Ctrl+R recargan los datos de la pantalla (útil en la app de Windows)
  HardwareKeyboard.instance.addHandler(refreshKeyHandler);
  // Flechas arriba y abajo (y Re Pág / Av Pág) desplazan la pantalla, como la barra
  HardwareKeyboard.instance.addHandler(scrollKeyHandler);
  runApp(const ParqueaderoApp());
  // La sesión guardada se revisa mientras se ve la pantalla de bienvenida (antes se veía una pantalla en blanco)
  unawaited(session.init());
}

class ParqueaderoApp extends StatelessWidget {
  const ParqueaderoApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Se reconstruye al cambiar entre modo claro y oscuro
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeController,
      builder: (context, mode, _) => MaterialApp(
        title: 'Nueva Castilla Etapa 3 Parking',
        debugShowCheckedModeBanner: false,
        // Todo en español de Colombia: calendario, reloj, botones de los diálogos
        locale: const Locale('es', 'CO'),
        supportedLocales: const [Locale('es', 'CO'), Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: buildTheme(),
        darkTheme: buildTheme(brightness: Brightness.dark),
        themeMode: mode,
        // Las flechas desplazan la pantalla en lugar de mover la selección del menú
        actions: <Type, Action<Intent>>{
          ...WidgetsApp.defaultActions,
          DirectionalFocusIntent: ArrowScrollAction(),
          ScrollIntent: PageScrollAction(),
        },
        // Tamaño de letra elegido con «A+», sobre el tamaño que tenga el dispositivo
        builder: (context, child) => ValueListenableBuilder<int>(
          valueListenable: fontController,
          builder: (context, size, _) {
            final mq = MediaQuery.of(context);
            final base = mq.textScaler.scale(1);
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(base * FontSizeController.factorFor(size))),
              child: child ?? const SizedBox(),
            );
          },
        ),
        home: const _StartGate(),
      ),
    );
  }
}

/// Muestra la pantalla de bienvenida al abrir la app (al menos 2 segundos, para que se vea la animación,
/// o hasta que termine de revisar la sesión) y luego pasa con un desvanecido al inicio de sesión o al menú.
class _StartGate extends StatefulWidget {
  const _StartGate();

  @override
  State<_StartGate> createState() => _StartGateState();
}

class _StartGateState extends State<_StartGate> {
  bool _minDone = false;
  bool _slow = false;
  late final Timer _minTimer;
  late final Timer _slowTimer;

  @override
  void initState() {
    super.initState();
    _minTimer = Timer(const Duration(milliseconds: 2000), () {
      if (mounted) setState(() => _minDone = true);
    });
    _slowTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _minTimer.cancel();
    _slowTimer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final showSplash = !session.ready || !_minDone;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 500),
          child: showSplash
              ? SplashScreen(key: const ValueKey('splash'), slow: _slow)
              : KeyedSubtree(key: const ValueKey('app'), child: _home()),
        );
      },
    );
  }

  Widget _home() {
    final user = session.user;
    if (user == null) return const LoginScreen();
    // La primera vez, cada usuario (administrador, guarda o residente) debe aceptar el aviso de privacidad
    if (!user.acceptedPrivacy) return const PrivacyConsentScreen();
    // La clave cambia con el usuario para reiniciar la navegación al cambiar de cuenta
    return HomeShell(key: ValueKey('home-${user.id}'));
  }
}
