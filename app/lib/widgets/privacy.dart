import 'package:flutter/material.dart';

import '../core/session.dart';
import '../core/theme.dart';
import 'common.dart';

/// Aviso de privacidad (Ley 1581 de 2012 y Decreto 1377 de 2013, protección de datos personales).
/// Se abre desde la pantalla de inicio de sesión y desde «Ayuda».
const privacySections = [
  (
    'Responsable',
    'La Administración del Conjunto Residencial Nueva Castilla Etapa 3 es la responsable del tratamiento de los '
        'datos registrados en Nueva Castilla Etapa 3 Parking.'
  ),
  (
    'Datos que se guardan',
    'Nombre, tipo y número de documento, casa, si es propietario o arrendatario, teléfono, correo, vehículos y '
        'placas, estado de cuenta con la administración, si requiere celda para personas con discapacidad, las '
        'entradas y salidas del parqueadero y el usuario con su fecha de último ingreso, la contraseña se guarda '
        'cifrada y nadie puede verla, ni siquiera la administración.'
  ),
  (
    'Datos sensibles',
    'Si requiere una celda para personas con discapacidad es un dato sensible, responderlo es opcional, solo se usa '
        'para asignar las celdas preferenciales en el sorteo y no se le niega el servicio si prefiere no darlo.'
  ),
  (
    'Para qué se usan',
    'Solo para administrar el parqueadero comunitario: hacer los sorteos y asignar las celdas, controlar el '
        'ingreso en la portería, enviar avisos por la aplicación y por correo, generar reportes para la '
        'administración y mantener la seguridad del sistema, sin venderlos ni compartirlos con terceros.'
  ),
  (
    'Quién puede verlos',
    'La administración ve los datos de todos los residentes, el guarda solo ve lo necesario para autorizar el '
        'ingreso (placa, nombre, casa y celda) y cada residente ve únicamente sus propios datos, por eso en el mapa '
        'de disponibilidad no aparecen datos de otros residentes.'
  ),
  (
    'Cuánto tiempo se guardan',
    'Mientras usted viva en el conjunto y use el parqueadero, cuando deje de hacerlo la administración desactiva '
        'su cuenta, y las copias de seguridad automáticas se borran solas al cumplir 30 días.'
  ),
  (
    'Sus derechos',
    'Puede conocer, actualizar y corregir sus datos, pedir prueba de esta autorización, saber cómo se usan, '
        'revocar la autorización o pedir que se eliminen cuando no exista un deber legal o contractual de '
        'conservarlos, y presentar quejas ante la Superintendencia de Industria y Comercio.'
  ),
  (
    'Cómo ejercerlos',
    'Acérquese a la administración del conjunto o escríbale al correo de la administración, las consultas se '
        'responden en máximo 10 días hábiles y los reclamos en máximo 15 días hábiles.'
  ),
  (
    'Autorización',
    'Al registrarse en el conjunto e ingresar a la aplicación, usted autoriza el tratamiento de sus datos para '
        'los fines descritos en este aviso.'
  ),
];

Future<void> showPrivacyNotice(BuildContext context) => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Aviso de privacidad'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Tratamiento de datos personales según la Ley 1581 de 2012.',
                    style: TextStyle(fontStyle: FontStyle.italic)),
                for (final s in privacySections) ...[
                  const SizedBox(height: 12),
                  Text(s.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(s.$2),
                ],
              ],
            ),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendido'))],
      ),
    );

/// Pantalla que aparece al iniciar sesión mientras el usuario no haya aceptado el aviso.
/// «Acepto» guarda la autorización en el servidor; «No acepto» cierra la sesión.
class PrivacyConsentScreen extends StatefulWidget {
  const PrivacyConsentScreen({super.key});

  @override
  State<PrivacyConsentScreen> createState() => _PrivacyConsentScreenState();
}

class _PrivacyConsentScreenState extends State<PrivacyConsentScreen> {
  bool _busy = false;

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      await session.acceptPrivacy();
    } catch (e) {
      if (mounted) showSnack(context, 'No se pudo guardar la aceptación: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decline() async {
    final ok = await confirm(
      context,
      'No acepto',
      'Sin aceptar el aviso de privacidad no es posible usar la aplicación. ¿Desea cerrar la sesión?',
      ok: 'Cerrar sesión',
    );
    if (ok) session.logout();
  }

  @override
  Widget build(BuildContext context) {
    final name = session.user?.displayName ?? '';
    return Scaffold(
      appBar: AppBar(
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
        title: const Text('Aviso de privacidad'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: MaxWidth(
                width: 720,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text('Hola, $name', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    const Text(
                      'Antes de continuar, lea cómo se tratan sus datos personales según la Ley 1581 de 2012, '
                      'solo se le pide una vez.',
                    ),
                    for (final s in privacySections) ...[
                      const SizedBox(height: 14),
                      Text(s.$1, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.blue)),
                      const SizedBox(height: 2),
                      Text(s.$2),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 12,
                runSpacing: 8,
                children: [
                  TextButton(onPressed: _busy ? null : _decline, child: const Text('No acepto')),
                  FilledButton.icon(
                    onPressed: _busy ? null : _accept,
                    icon: const Icon(Icons.check),
                    label: const Text('Acepto el tratamiento de mis datos'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
