# 🌧️ RadarCAT
[![Android Build & Release](https://github.com/oriolgds/radarcat/actions/workflows/android-build.yml/badge.svg)](https://github.com/oriolgds/radarcat/actions/workflows/android-build.yml)
> **Aplicació meteorològica d'alta precisió per a Catalunya amb estètica Apple Liquid Glass.**

RadarCAT és una aplicació multiplataforma desenvolupada en **Flutter** per a la visualització en temps real i alta resolució del radar de precipitacions, satèl·lit d'última generació (EUMETSAT MTG), xarxes d'estacions automàtiques (XEMA) i predicció meteorològica municipal i general del **Servei Meteorològic de Catalunya (Meteocat)**.

Dissenyada sota els principis d'**Apple Liquid Crystal UI** (inspirada en visionOS i iOS 18 Weather), combinant translucidesa òptica, vores especulars, física de molls orgànica (*jelly physics*) i un rendiment bloquejat a **60 / 120 FPS**.

---

## ✨ Característiques Principals

### 📡 Radar de Precipitació en Temps Real & Nowcasting (+1h)
* **Composició Oficial Meteocat:** Reflectivitat en modes **Pluja**, **Pluja/Neu** i **Precipitació Acumulada**.
* **Chrono-Scrubber iOS 18:**
  * Línia de temps interactiva amb regla de barres verticals dissenyades mitjançant `CustomPainter`.
  * **Observació (Passat):** Barres arrodonides en cian lluminós per al seguiment de tempestes dels darrers minuts.
  * **Límit «ARA»:** Marcador destacat amb etiqueta dinàmica per saber exactament el fotograma en directe.
  * **Predicció a Curt Termini (+1h):** Ticks dobles en tonalitats violeta per identificar la projecció futura de precipitació de forma immediata.
  * Lluentor dinàmica a la lent (*playhead*), marques horàries cada 30 minuts i resposta hàptica d'alta precisió en canviar de fotograma.
* **Cabecera Contextual Intel·ligent:** Botó Play/Pause de cristall líquid, xifres tabulades i indicadors dinàmics (`EN DIRECTE`, `Fa X min · Observació`, `En +X min · Previsió`).
* **Selector Desacoblat «Radar | Predicció»:** Càpsula independent que flota concèntricament sobre la barra de navegació.

### 🛰️ Satèl·lit EUMETSAT MTG (Tercera Generació)
* Imatges **GeoColour RGB** d'alta resolució actualitzades cada 10 minuts mitjançant serveis WMS.
* **Mode «Només núvols»** amb eliminació automàtica del fons terrestre per superposar les masses nuvoloses directament sobre la cartografia.
* Precarrega multienfilada i cau de teseles en memòria i disc.

### 🌡️ Xarxa d'Estacions Meteorològiques (XEMA) & Estimació Puntual
* **Càlcul al toc:** Toca qualsevol coordenada de Catalunya per estimar la precipitació acumulada mitjançant integració trapezoidal de reflectivitats de radar.
* **Fulla de Detall d'Estació Líquida:** Desplegament interactiu 1:1 seguint el dit que transforma el reproductor del radar en una fitxa completa de dades d'estació (temperatura, vent, pressió, humitat i gràfiques d'evolució temporal).

### ☀️ Predicció Municipal & Catalunya General
* **Previsió per municipi a 7 dies:**
  * Franja horària «Properes 24 hores» neta i aerodinàmica sense sobrecàrrega visual.
  * Projecció de 7 dies amb columnes alineades al mil·límetre, xifres tabulades i barres de rang tèrmic amb fons de ranura translúcida.
  * Targetes modulars de vent, humitat, sensació tèrmica i radiació solar.
* **Iconografia Multicapa Apple Weather:**
  * Disseny vectorial nadiu mitjançant `CustomPainter` amb discs solars degradats, núvols perla volumètrics i gotes d'aigua (#5AC8FA).
  * Substitució total d'icones Material per la col·lecció oficial **Cupertino SF Symbols**.
* **Predicció General de Catalunya:**
  * Selector de períodes (Matí / Tarda) i dies (Avui, Demà, Passat demà).
  * Mapa oficial de símbols de Catalunya i avisos per Situació Meteorològica de Perill (SMP).

### 🗺️ Cartografia & Capes Administratives (ICGC)
* **Mapes Base:** Carto Light, OpenStreetMap, Google Maps Híbrid, Ortofoto PNOA i Relleu Topogràfic (Hillshade).
* **Divisions Administratives Oficials:** Límits i etiquetes de comarques i termes municipals mitjançant serveis WFS GeoJSON de l'Institut Cartogràfic i Geològic de Catalunya.
* **Cerca de Municipis:** Buscador integrat amb autocompletat instantani centrat en territori català i gestor de punts preferits.

---

## 🎨 Arquitectura de Disseny: Apple Liquid Glass

RadarCAT implementa un sistema visual basat en l'estètica **Apple Liquid Glass**:

* **Translucidesa cristal·lina:** Capes de vidre (`sigma 20–28px`) que permeten que els nuclis de precipitació del radar i els núvols del satèl·lit brillin a través de la interfície.
* **Bords especulars direccionals:** Vores amb `LinearGradient` (resplendor blanc al cantó superior-esquerre i atenuació subtil a l'inferior-dret) per simular bisells de lent física.
* **Superel·lipses contínues:** Radis de curvatura d'estil Apple en totes les targetes i píndoles flotants.
* **Aïllament GPU a 120 FPS:** Ús estricte de `RepaintBoundary` en tots els elements d'alta freqüència de refresc (scrubbers, agulles, rellotges i animacions) per no invalidar el `BackdropFilter` ni provocar caigudes de fotogrames sobre el mapa interactiu.

---

## 🛠️ Stack Tecnològic

| Component | Tecnologia |
|---|---|
| **Framework** | [Flutter](https://flutter.dev/) (Canal Estable, Dart 3.13+) |
| **Arquitectura d'Estat** | [Flutter Riverpod](https://pub.dev/packages/flutter_riverpod) |
| **Motor de Mapes** | [flutter_map](https://pub.dev/packages/flutter_map) + [latlong2](https://pub.dev/packages/latlong2) |
| **Base de Dades Local** | [Drift](https://pub.dev/packages/drift) (SQLite reactiu per a preferits i dades offline) |
| **Gràfiques Vectorials** | [fl_chart](https://pub.dev/packages/fl_chart) |
| **Client HTTP & Networking** | [Dio](https://pub.dev/packages/dio) |
| **Optimització de Refresc** | [flutter_displaymode](https://pub.dev/packages/flutter_displaymode) (desbloqueig de 90Hz / 120Hz a Android) |
| **Observabilitat** | Firebase Core & Crashlytics |

---

## 🌐 Fonts de Dades i Serveis Oficials

* **[Servei Meteorològic de Catalunya (Meteocat)](https://www.meteo.cat/):** Teseles TMS de radar compost (reflectivitat, precipitació i nowcasting), API d'estacions XEMA i predicció municipal/general.
* **[Institut Cartogràfic i Geològic de Catalunya (ICGC)](https://www.icgc.cat/):** Serveis WFS per a límits comarcals i municipals de Catalunya.
* **[EUMETSAT](https://www.eumetsat.int/):** Servei WMS de satèl·lit d'última generació *Meteosat Third Generation* (MTG GeoColour).
* **[Instituto Geográfico Nacional (IGN)](https://www.ign.es/):** Ortofotos PNOA d'alta resolució.

---

## 🚀 Instal·lació i Desenvolupament

### Prerequisits
* **Flutter SDK:** Versió 3.22 o superior recomanada.
* **Android Studio / Xcode:** Per a emuladors o dispositius físics amb Android / iOS.

### Passos d'instal·lació

1. **Clonar el repositori:**
   ```bash
   git clone https://github.com/oriolgds/radarcat.git
   cd radarcat
   ```

2. **Instal·lar dependències:**
   ```bash
   flutter pub get
   ```

3. **Executar l'anàlisi de codi:**
   ```bash
   flutter analyze
   ```

4. **Executar la suite de proves:**
   ```bash
   flutter test
   ```

5. **Llançar l'aplicació:**
   ```bash
   flutter run
   ```

---

## 📄 Llicència

Aquest projecte es distribueix sota la llicència indicada al repositori. Les dades meteorològiques i cartogràfiques pertanyen als seus respectius organismes oficials (Meteocat, ICGC, EUMETSAT i IGN).
