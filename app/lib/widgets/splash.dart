import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Pantalla de bienvenida al abrir la app: el logo aparece con un pequeño rebote y un brillo suave,
/// luego el nombre del conjunto y una barra de carga. Mientras tanto la app revisa la sesión guardada.
/// Si el servidor tarda (en el plan gratuito puede estar dormido), avisa que se está conectando.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.slow = false});

  /// true cuando la conexión con el servidor está tardando más de lo normal.
  final bool slow;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..forward();
  // Barra de carga que se llena de izquierda a derecha mientras dura la bienvenida
  late final AnimationController _bar =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))..forward();
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);

  Animation<double> _part(double begin, double end, [Curve curve = Curves.easeOut]) =>
      CurvedAnimation(parent: _intro, curve: Interval(begin, end, curve: curve));

  @override
  void dispose() {
    _intro.dispose();
    _bar.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logoScale = Tween<double>(begin: 0.6, end: 1).animate(_part(0, 0.55, Curves.easeOutBack));
    final textSlide = Tween<Offset>(begin: const Offset(0, 0.35), end: Offset.zero).animate(_part(0.35, 0.8));
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.navy, AppColors.blue],
          ),
        ),
        child: Stack(
          children: [
            // Círculos decorativos de fondo
            Positioned(top: -90, right: -70, child: _bubble(240, 14)),
            Positioned(bottom: -110, left: -80, child: _bubble(280, 11)),
            Positioned(top: 120, left: -40, child: _bubble(90, 9)),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FadeTransition(
                      opacity: _part(0, 0.35),
                      child: ScaleTransition(
                        scale: logoScale,
                        child: AnimatedBuilder(
                          animation: _pulse,
                          builder: (context, child) => Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.white.withAlpha(40 + (30 * _pulse.value).round()),
                                  blurRadius: 30 + 22 * _pulse.value,
                                  spreadRadius: 4 + 6 * _pulse.value,
                                ),
                              ],
                            ),
                            child: child,
                          ),
                          child: const BrandLogo(size: 150),
                        ),
                      ),
                    ),
                    const SizedBox(height: 30),
                    FadeTransition(
                      opacity: _part(0.35, 0.8),
                      child: SlideTransition(
                        position: textSlide,
                        child: const Column(
                          children: [
                            Text(
                              'Nueva Castilla',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'ETAPA 3 · PARKING',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 36),
                    FadeTransition(
                      opacity: _part(0.6, 1),
                      child: AnimatedBuilder(
                        animation: _bar,
                        builder: (context, _) {
                          // Si terminó de llenarse y el servidor sigue despertando, la barra queda en movimiento
                          final waiting = _bar.isCompleted && widget.slow;
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(
                              width: 280,
                              height: 7,
                              child: waiting
                                  ? const LinearProgressIndicator(
                                      minHeight: 7,
                                      backgroundColor: Colors.white24,
                                      color: AppColors.green,
                                    )
                                  : DecoratedBox(
                                      decoration: const BoxDecoration(color: Colors.white24),
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: FractionallySizedBox(
                                          widthFactor: Curves.easeInOut.transform(_bar.value),
                                          heightFactor: 1,
                                          child: const DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: AppColors.green,
                                              borderRadius: BorderRadius.all(Radius.circular(8)),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    AnimatedOpacity(
                      opacity: widget.slow ? 1 : 0,
                      duration: const Duration(milliseconds: 400),
                      child: const Text(
                        'Conectando con el servidor…',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 22,
              child: FadeTransition(
                opacity: _part(0.7, 1),
                child: const Text(
                  'Conjunto Residencial Nueva Castilla Etapa 3',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bubble(double size, int alpha) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(alpha)),
      );
}
