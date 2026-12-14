import 'package:flutter/material.dart';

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
        'entradas y salidas del parqueadero, y el usuario con su fecha de último ingreso. La contraseña se guarda '
        'cifrada y nadie puede verla, ni siquiera la administración.'
  ),
  (
    'Para qué se usan',
    'Solo para administrar el parqueadero comunitario: hacer los sorteos y asignar las celdas, controlar el '
        'ingreso en la portería, enviar avisos por la aplicación y por correo, generar reportes para la '
        'administración y mantener la seguridad del sistema. No se venden ni se comparten con terceros.'
  ),
  (
    'Quién puede verlos',
    'La administración ve los datos de todos los residentes. El guarda solo ve lo necesario para autorizar el '
        'ingreso (placa, nombre, casa y celda). Cada residente ve únicamente sus propios datos; en el mapa de '
        'disponibilidad no aparecen datos de otros residentes.'
  ),
  (
    'Sus derechos',
    'Puede conocer, actualizar y corregir sus datos, pedir prueba de esta autorización, saber cómo se usan, '
        'revocar la autorización o pedir que se eliminen cuando no exista un deber legal o contractual de '
        'conservarlos, y presentar quejas ante la Superintendencia de Industria y Comercio.'
  ),
  (
    'Cómo ejercerlos',
    'Acérquese a la administración del conjunto o escríbale al correo de la administración. Las consultas se '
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
