# 🌧️ RadarCAT

Aplicación meteorológica multiplataforma desarrollada en **Flutter**, diseñada para la visualización en tiempo real y alta resolución del radar de precipitaciones, satélite y datos geoespaciales de **Catalunya**.

---

## ✨ Características Principales

* 📡 **Radar en Tiempo Real (Meteocat):**
  * Modos de reflectividad: **Lluvia**, **Lluvia/Nieve** y **Precipitación Acumulada**.
  * Línea de tiempo interactiva de 2.7 horas (27 fotogramas a intervalos de 6 minutos).
  * Reproducción continua, scrubbing fluido y caché en memoria.
* 🛰️ **Capa de Satélite (EUMETSAT MTG):**
  * Imágenes GeoColour RGB cada 10 minutos vía WMS.
  * Modo de visualización optimizada "Només núvols".
* 🗺️ **Cartografía y Capas Administrativas (ICGC):**
  * Múltiples mapas base: Carto Light, OpenStreetMap, Google Maps, Ortofoto PNOA e Hillshade.
  * Límites y etiquetas comarcales y términos municipales interactivos vía WFS GeoJSON.
* 💧 **Cálculo de Precipitación Puntual:**
  * Estimación de lluvia acumulada (última hora) al tocar cualquier punto del mapa.
  * Gráfica de evolución temporal integrada mediante muestreo e integración trapezoidal de reflectividades.
* 📍 **Geolocalización y Orientación:**
  * Indicador de posición en tiempo real con radio de precisión y cono de rumbo (brújula).
* 🔍 **Buscador de Municipios:**
  * Autocompletado rápido centrado en Catalunya con opción de fijar chinchetas.
* 🎛️ **Control Total de Visualización:**
  * Ajuste fino e independiente de opacidades, tamaño de tipografías y leyendas de color.

---

## 🛠️ Stack Tecnológico

* **Framework:** [Flutter](https://flutter.dev/) (Canal estable)
* **Motor de Mapas:** [`flutter_map`](https://pub.dev/packages/flutter_map) + [`latlong2`](https://pub.dev/packages/latlong2)
* **Gestión de Estado:** [`flutter_riverpod`](https://pub.dev/packages/flutter_riverpod)
* **Sensores y Ubicación:** [`geolocator`](https://pub.dev/packages/geolocator) & [`flutter_compass`](https://pub.dev/packages/flutter_compass)
* **Gráficas:** [`fl_chart`](https://pub.dev/packages/fl_chart)
* **Networking & HTTP:** [`dio`](https://pub.dev/packages/dio)

---

## 🌐 Fuentes de Datos y Servicios

* **Servei Meteorològic de Catalunya (Meteocat):** Teselas ráster TMS de radar compuesto y tipo de precipitación.
* **Institut Cartogràfic i Geològic de Catalunya (ICGC):** Servicios WFS para divisiones administrativas (comarcas y municipios).
* **EUMETSAT:** Servicio WMS del satélite *Meteosat Third Generation* (MTG GeoColour).
* **Instituto Geográfico Nacional (IGN):** Ortofotos PNOA.
* **OpenStreetMap / Nominatim:** Geocodificación y búsqueda de entidades territoriales.

---

## 🚀 Instalación y Puesta en Marcha

### Prerrequisitos
* Flutter SDK (3.22 o superior recomendado).
* Android Studio / Xcode configurados para emulación o despliegue físico.

### Pasos

1. **Clonar el repositorio:**
   ```bash
   git clone [https://github.com/tu-usuario/radarcat.git](https://github.com/tu-usuario/radarcat.git)
   cd radarcat