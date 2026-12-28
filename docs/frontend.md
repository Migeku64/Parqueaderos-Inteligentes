# Frontend

Una sola aplicación en Flutter para Windows, Android e iOS. No guarda datos propios: todo lo pide a la API,
por eso el PC y el celular ven lo mismo al mismo tiempo. Toda la interfaz está en español de Colombia.

```
app/lib/
├── main.dart          arranca la app, el tema y el idioma
├── core/              sesión, API, tiempo real, navegación, tema, formatos y archivos
├── screens/
│   ├── login_screen.dart
│   ├── home_shell.dart  menú según el rol y perfil
│   ├── admin/           panel, residentes, ciclos, reportes, usuarios, auditoría
│   ├── guard/           control de acceso
│   ├── resident/        mi parqueadero, sorteos y ayuda
│   └── shared/          mapa, movimientos y notificaciones
└── widgets/           componentes comunes y aviso de privacidad
```

## Pantallas por rol

| Rol | Pantallas | Menú en el celular |
|---|---|---|
| Administrador | Inicio, Mapa, Residentes, Ciclos y sorteos, Control de acceso, Movimientos, Reportes, Usuarios, Auditoría y respaldos | Menú lateral |
| Guarda | Control de acceso, Mapa, Movimientos | Barra inferior |
| Residente | Mi parqueadero, Sorteos, Disponibilidad, Ayuda | Barra inferior |

Todos tienen la campana de notificaciones, el modo claro u oscuro, el tamaño de letra (A+), la recarga con F5 o Ctrl+R, el desplazamiento con las flechas y el menú del perfil
(cambiar contraseña, cerrar sesión e ingreso anterior).
