# Pivote – pack de íconos

Paleta: darkBg #0A0C10 · darkBg1 #11141C · darkBg2 #171B26 · darkBg3 #1F2433 · darkBg4 #282F42 · glifo blanco.

## Estructura
- `master/`   PNG 1024 para `flutter_launcher_icons` (ícono full-bleed sin alfa, foreground/background/monochrome adaptativos).
- `android/res/`   Carpetas `mipmap-*` y `drawable-*` listas para copiar a `android/app/src/main/res/`
  (legacy, round, adaptive 108dp con zona segura, monochrome para íconos temáticos de Android 13+, ícono de notificación `ic_stat_pivote`).
  `play-store-icon-512.png` para Google Play.
- `ios/AppIcon.appiconset/`   Set completo + Contents.json (sin canal alfa, sin esquinas redondeadas: iOS aplica la máscara).
- `web/`   favicon.ico (16/32/48), favicon.png, Icon-192/512, Icon-maskable-192/512, apple-touch-icon.
- `splash/splash.png`   Glifo blanco transparente 1152×1152 (cabe en el círculo de 768px de Android 12).
- `svg/`   Vectores: los logos recortados + las variantes maestras.

## Reglas aplicadas
- iOS / Play Store: cuadrado completo, opaco, sin bordes redondeados. Glifo al 58% del lado.
- Android adaptive: lienzo 108dp; el glifo (38%) queda dentro de los 66dp seguros; el fondo ya trae el degradado pensado para la ventana visible de 72dp.
- Tamaños chicos (favicon, 16–48px): glifo más grande (70%) para que se lea.
- Notificación: blanco sobre transparente, 24dp base (24/36/48/72/96 px).

## flutter_launcher_icons (pubspec.yaml)
```yaml
dev_dependencies:
  flutter_launcher_icons: ^0.14.1

flutter_launcher_icons:
  android: true
  ios: true
  image_path: "assets/icon/app-icon-1024.png"
  remove_alpha_ios: true
  min_sdk_android: 21
  adaptive_icon_background: "assets/icon/adaptive-background-1024.png"
  adaptive_icon_foreground: "assets/icon/adaptive-foreground-1024.png"
  adaptive_icon_monochrome: "assets/icon/adaptive-monochrome-1024.png"
  web:
    generate: true
    image_path: "assets/icon/app-icon-1024.png"
    background_color: "#0A0C10"
    theme_color: "#0A0C10"
```
Ejecutar: `dart run flutter_launcher_icons`

## flutter_native_splash
```yaml
flutter_native_splash:
  color: "#0A0C10"
  image: assets/splash/splash.png
  android_12:
    color: "#0A0C10"
    image: assets/splash/splash.png
```
Ejecutar: `dart run flutter_native_splash:create`
