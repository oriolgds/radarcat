---
name: apple-liquid-glass
description: Sistema de diseño Apple Liquid Glass (visionOS / iOS Weather style) de ultra-alto rendimiento para RadarCAT. Evita el AI slop usando bordes especulares, superelipses y presupuesto estricto de GPU/Impeller.
---

# Apple Liquid Glass UI & Performance Architecture (RadarCAT)

Cuando diseñes o modifiques cualquier widget en `lib/presentation/`, TIENES PROHIBIDO usar componentes Material estándar (`Card`, `ListTile`, `ElevatedButton`, `BottomSheet` sin estilizar) o "glassmorphism" genérico (`Border.all(color: Colors.white24)`).

## 1. Leyes Ópticas del Cristal Líquido (Anti-Slop)
1. **Prohibido el borde plano uniforme:** El cristal real refleja la luz de forma direccional. Todo contenedor de cristal DEBE usar el pintor especular (`LiquidGlassRimPainter`) con gradiente de borde desde `topLeft` (`white` al 45%) hacia `center` (`white` al 5%) y rebote en `bottomRight` (`white` al 18%).
2. **Geometría de Gota (Squircle):** Para tarjetas y paneles (`radius >= 16`), usa curvatura continua estilo Apple o radios concéntricos estrictos: si el panel exterior tiene `R_out = 24` y `padding = 8`, el botón o tarjeta interna DEBE tener `R_in = 16` ($24 - 8 = 16$).
3. **Volumen Interno (Refracción):** Toda superficie de cristal lleva un `LinearGradient` de relleno diagonal (`begin: Alignment(-0.8, -1.0)`, `end: Alignment(0.8, 1.0)`) que simula la curvatura de la lente, nunca un color plano con `.withOpacity()`.
4. **Tipografía Técnica + SF Style:**
   - Números (dBZ, mm/h, temperaturas XEMA, horas del timeline): SIEMPRE con `FontFeature.tabularFigures()` para que la interfaz jamás tiemble al arrastrar el `timeline_slider`.
   - Jerarquía por luminancia (blanco `0.95` primario, `0.60` secundario, `0.38` etiquetas en mayúsculas con `letterSpacing: 0.8`), nunca por colores chillones.

## 2. Presupuesto de GPU y Rendimiento (60/120 FPS sobre `flutter_map`)
- **MÁXIMO 3 `BackdropFilter` activos simultáneamente en pantalla** (ej. SearchBar superior, Timeline inferior, BottomSheet/Panel).
- **PROHIBIDO `BackdropFilter` dentro de:**
  - `MarkerLayer` de `radar_map_view.dart` (estaciones XEMA, popups).
  - `ListView.builder` / `SliverList` (`favorites_screen.dart`, `station_detail_screen.dart`).
  - En estos casos, usa `CupertinoLiquidGlass(enableBlur: false)` (modo *Optical Fake Glass*: mantiene el borde especular, el gradiente de lente y la sombra ambiental con coste 0 de `SaveLayer`).
- **PROHIBIDO usar `Opacity` widget** para animar apariciones sobre cristal (rompe el `BackdropFilter` y crea buffers intermedios). Usa colores interpolados o `FadeTransition` aislado.
- Todo contenedor con `enableBlur: true` debe aislar sus hijos dinámicos con `RepaintBoundary` para que mover el slider del radar no re-rasterice el cristal.

## 3. Física Táctil (Micro-interacciones)
- Ningún botón usa `InkWell` ni el *ripple* de Android.
- Todo elemento interactivo usa física de resorte: al tocar (`onTapDown`), escala a `0.96` en `90ms` (`Curves.easeOutCubic`), aumenta un `8%` el brillo especular del borde y dispara `HapticFeedback.selectionClick()`.