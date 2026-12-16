import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Un requisito de la contraseña y si ya se cumple.
class PasswordRule {
  const PasswordRule(this.label, this.ok);

  final String label;
  final bool ok;
}

/// Requisitos de una contraseña segura (los mismos que exige el servidor).
List<PasswordRule> passwordRules(String pw) => [
      PasswordRule('8 caracteres o más', pw.length >= 8),
      PasswordRule('Una mayúscula', RegExp(r'\p{Lu}', unicode: true).hasMatch(pw)),
      PasswordRule('Una minúscula', RegExp(r'\p{Ll}', unicode: true).hasMatch(pw)),
      PasswordRule('Un número', RegExp(r'\p{N}', unicode: true).hasMatch(pw)),
      PasswordRule('Un carácter especial (por ejemplo ! # \$ % & *)',
          RegExp(r'[^\p{L}\p{N}\s]', unicode: true).hasMatch(pw)),
    ];

/// 0 = vacía, 1 = débil, 2 = media, 3 = segura (cumple todos los requisitos).
int passwordStrength(String pw) {
  if (pw.isEmpty) return 0;
  final met = passwordRules(pw).where((r) => r.ok).length;
  if (met == 5) return 3;
  if (met >= 3) return 2;
  return 1;
}

String strengthLabel(int s) => const ['', 'Débil', 'Media', 'Segura'][s.clamp(0, 3)];

bool isStrongPassword(String pw) => passwordStrength(pw) == 3;

/// Barra de seguridad (débil, media o segura) con la lista de requisitos.
/// Cada requisito lleva ícono y texto, así no depende solo del color.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({super.key, required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final s = passwordStrength(password);
    final color = switch (s) {
      3 => AppColors.green,
      2 => AppColors.amber,
      _ => AppColors.red,
    };
    final hint = Theme.of(context).hintColor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: s / 3,
                  minHeight: 6,
                  color: color,
                  backgroundColor: hint.withAlpha(40),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              s == 0 ? 'Seguridad' : 'Seguridad: ${strengthLabel(s)}',
              style: TextStyle(fontWeight: FontWeight.w700, color: s == 0 ? hint : color),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (final r in passwordRules(password))
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                Icon(r.ok ? Icons.check_circle : Icons.radio_button_unchecked,
                    size: 16, color: r.ok ? AppColors.green : hint),
                const SizedBox(width: 6),
                Expanded(child: Text(r.label, style: const TextStyle(fontSize: 12.5))),
              ],
            ),
          ),
      ],
    );
  }
}
