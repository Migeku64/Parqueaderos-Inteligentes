import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/session.dart';
import 'core/theme.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'widgets/privacy.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await session.init();
  await themeController.load();
  await fontController.load();
  runApp(const ParqueaderoApp());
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
        // «Letra grande»: agranda la letra de toda la app sobre el tamaño que tenga el dispositivo
        builder: (context, child) => ValueListenableBuilder<bool>(
          valueListenable: fontController,
          builder: (context, big, _) {
            final mq = MediaQuery.of(context);
            final base = mq.textScaler.scale(1);
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(base * FontSizeController.factorFor(big))),
              child: child ?? const SizedBox(),
            );
          },
        ),
        home: ListenableBuilder(
          listenable: session,
          builder: (context, _) {
            if (!session.ready) {
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            final user = session.user;
            if (user == null) return const LoginScreen();
            // La primera vez, cada usuario (administrador, guarda o residente) debe aceptar el aviso de privacidad
            if (!user.acceptedPrivacy) return const PrivacyConsentScreen();
            // La clave cambia con el usuario para reiniciar la navegación al cambiar de cuenta
            return HomeShell(key: ValueKey('home-${user.id}'));
          },
        ),
      ),
    );
  }
}
