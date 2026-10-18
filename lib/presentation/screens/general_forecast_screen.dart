import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/weather_symbol_helper.dart';
import '../../data/datasources/catalonia_cities_datasource.dart';
import '../../domain/entities/forecast_entities.dart';
import '../providers/forecast_providers.dart';
import '../widgets/cupertino_glass.dart';
import 'municipal_forecast_screen.dart';

/// Screen displaying official Catalonia 3-day general weather prediction and SMP warnings.
/// Adheres strictly to the Apple Liquid Crystal UI design system.
class GeneralForecastScreen extends ConsumerStatefulWidget {
  const GeneralForecastScreen({super.key});

  @override
  ConsumerState<GeneralForecastScreen> createState() =>
      _GeneralForecastScreenState();
}

class _GeneralForecastScreenState extends ConsumerState<GeneralForecastScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final MapController _miniMapController = MapController();

  @override
  void dispose() {
    _searchController.dispose();
    _miniMapController.dispose();
    super.dispose();
  }

  void _openMunicipality(CataloniaCity city) {
    Navigator.of(context).push(
      LiquidPageRoute(
        builder: (_) => MunicipalForecastScreen(
          municipalityName: city.name,
          comarca: city.comarca,
          lat: city.lat,
          lon: city.lon,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final generalAsync = ref.watch(generalForecastProvider);
    final selectedDayIdx = ref.watch(selectedGeneralDayIndexProvider);
    final selectedPeriod = ref.watch(selectedGeneralPeriodProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF142032),
              Color(0xFF0C131D),
              Color(0xFF080D14),
            ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // Top Glass App Bar
              _buildTopBar(),

              // Search Bar for Municipalities
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: _buildSearchBar(),
              ),

              // Filtered search results if querying
              if (_searchQuery.trim().isNotEmpty)
                Expanded(child: _buildSearchResultsList())
              else
                Expanded(
                  child: generalAsync.when(
                    data: (forecasts) {
                      if (forecasts.isEmpty) {
                        return const Center(
                          child: Text(
                            'No hi ha dades de predicció disponibles.',
                            style: TextStyle(color: Colors.white70),
                          ),
                        );
                      }

                      final safeDayIdx =
                          selectedDayIdx.clamp(0, forecasts.length - 1);
                      final currentDay = forecasts[safeDayIdx];

                      return RefreshIndicator(
                        color: const Color(0xFF007AFF),
                        backgroundColor: const Color(0xFF1C2738),
                        onRefresh: () async {
                          return ref.refresh(generalForecastProvider.future);
                        },
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                          children: [
                            // 1. Day Selector Pills
                            _buildDaySelector(forecasts, safeDayIdx),
                            const SizedBox(height: 14),

                            // 2. Active SMP Alerts Banner (if any)
                            if (currentDay.alerts.isNotEmpty) ...[
                              _buildAlertsSection(currentDay.alerts),
                              const SizedBox(height: 14),
                            ],

                            // 3. Interactive Catalonia Forecast Symbols Map Card
                            _buildForecastMapCard(currentDay, selectedPeriod),
                            const SizedBox(height: 14),

                            // 4. Variables cards (Estat del cel, Precipitació, etc.)
                            _buildVariablesCards(currentDay.variables),
                            const SizedBox(height: 20),

                            // 5. Municipal Quick Jump Section
                            _buildMunicipalShortcutSection(),
                            const SizedBox(height: 16),
                          ],
                        ),
                      );
                    },
                    loading: () => const Center(
                      child: CupertinoActivityIndicator(
                        color: Color(0xFF007AFF),
                        radius: 14,
                      ),
                    ),
                    error: (err, _) => Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            CupertinoIcons.exclamationmark_triangle_fill,
                            color: Color(0xFFFF9500),
                            size: 38,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Error en carregar la predicció',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          CupertinoButton(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 8,
                            ),
                            color: const Color(0xFF007AFF),
                            onPressed: () =>
                                ref.refresh(generalForecastProvider),
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          BouncyPressable(
            onTap: () => Navigator.of(context).maybePop(),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0x30182438),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.20),
                  width: 0.8,
                ),
              ),
              child: const Icon(
                CupertinoIcons.chevron_back,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Predicció General',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  'Catalunya · Servei Meteorològic',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          BouncyPressable(
            onTap: () => ref.refresh(generalForecastProvider),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0x30182438),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.20),
                  width: 0.8,
                ),
              ),
              child: const Icon(
                CupertinoIcons.arrow_clockwise,
                color: Colors.white70,
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return CupertinoGlassContainer(
      height: 44,
      borderRadius: 14,
      blurSigma: 12,
      backgroundColor: const Color(0x40162232),
      child: Row(
        children: [
          const SizedBox(width: 12),
          const Icon(
            CupertinoIcons.search,
            color: Colors.white54,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              cursorColor: const Color(0xFF007AFF),
              decoration: const InputDecoration(
                hintText: 'Cerca municipi (ex. Barcelona, Vic, Puigcerdà)...',
                hintStyle: TextStyle(color: Colors.white38, fontSize: 13.5),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 10),
              ),
              onChanged: (val) {
                setState(() => _searchQuery = val);
              },
            ),
          ),
          if (_searchQuery.isNotEmpty)
            GestureDetector(
              onTap: () {
                _searchController.clear();
                setState(() => _searchQuery = '');
              },
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Icon(
                  CupertinoIcons.clear_circled_solid,
                  color: Colors.white38,
                  size: 18,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchResultsList() {
    final query = _searchQuery.toLowerCase().trim();
    final matches = CataloniaCitiesDataSource.cities.where((c) {
      return c.name.toLowerCase().contains(query) ||
          c.comarca.toLowerCase().contains(query);
    }).take(15).toList();

    if (matches.isEmpty) {
      return const Center(
        child: Text(
          'Cap municipi trobat.',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: matches.length,
      itemBuilder: (context, idx) {
        final city = matches[idx];
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: BouncyPressable(
            onTap: () => _openMunicipality(city),
            child: CupertinoGlassContainer(
              borderRadius: 14,
              blurSigma: 10,
              backgroundColor: const Color(0x35182438),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const Icon(
                    CupertinoIcons.location_solid,
                    color: Color(0xFF007AFF),
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          city.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${city.comarca} (${city.province})',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    CupertinoIcons.chevron_right,
                    color: Colors.white38,
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDaySelector(List<GeneralForecast> forecasts, int selectedIdx) {
    final labels = <String>['Avui', 'Demà', 'Passat demà'];
    final options = <CupertinoPillOption<int>>[];

    for (var i = 0; i < forecasts.length && i < 3; i++) {
      final f = forecasts[i];
      final dayName = i < labels.length ? labels[i] : DateFormat('dd/MM').format(f.date);
      options.add(
        CupertinoPillOption<int>(
          value: i,
          label: '$dayName (${f.date.day}/${f.date.month})',
          icon: CupertinoIcons.calendar,
        ),
      );
    }

    return CupertinoSlidingPillControl<int>(
      selectedValue: selectedIdx,
      onValueChanged: (idx) {
        ref.read(selectedGeneralDayIndexProvider.notifier).state = idx;
      },
      options: options,
    );
  }

  Widget _buildAlertsSection(List<SmpAlert> alerts) {
    final activeAlerts = alerts.where((a) => a.isActive).toList();
    if (activeAlerts.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(
              CupertinoIcons.exclamationmark_triangle_fill,
              color: Color(0xFFFF9500),
              size: 16,
            ),
            SizedBox(width: 6),
            Text(
              'AVISOS SMP DE PERILL METEOROLÒGIC',
              style: TextStyle(
                color: Color(0xFFFF9500),
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final alert in activeAlerts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              decoration: BoxDecoration(
                color: Color(alert.dangerColorHex).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Color(alert.dangerColorHex).withValues(alpha: 0.45),
                  width: 1.0,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Color(alert.dangerColorHex),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Nivell ${alert.maxDanger.toInt()}/6',
                      style: const TextStyle(
                        color: Colors.black87,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          alert.meteorName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (alert.comment != null && alert.comment!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            alert.comment!,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                        if (alert.affectations.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Afecta a ${alert.affectations.length} comarques',
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 11.5,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildForecastMapCard(GeneralForecast forecast, int periodIdx) {
    final isMati = periodIdx == 0;
    final periodData = isMati ? forecast.morning : forecast.afternoon;
    final skyMarkers = periodData.sky;

    return CupertinoGlassContainer(
      borderRadius: 20,
      blurSigma: 16,
      backgroundColor: const Color(0x35182438),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(
                    CupertinoIcons.map_fill,
                    color: Color(0xFF007AFF),
                    size: 16,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Mapa de Símbols de Catalunya',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Period Toggle (Matí / Tarda)
                  Container(
                    height: 28,
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white12,
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      children: [
                        _buildPeriodPill('Matí', isMati, () {
                          ref.read(selectedGeneralPeriodProvider.notifier).state = 0;
                        }),
                        _buildPeriodPill('Tarda', !isMati, () {
                          ref.read(selectedGeneralPeriodProvider.notifier).state = 1;
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Recenter to Full Catalonia
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      _miniMapController.fitCamera(
                        CameraFit.bounds(
                          bounds: LatLngBounds(
                            const LatLng(40.48, 0.12),
                            const LatLng(42.90, 3.35),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                      );
                    },
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.15),
                          width: 0.8,
                        ),
                      ),
                      child: const Icon(
                        CupertinoIcons.arrow_counterclockwise,
                        size: 13,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Mini Map displaying official symbols over Catalonia
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 290,
              child: FlutterMap(
                mapController: _miniMapController,
                options: MapOptions(
                  initialCameraFit: CameraFit.bounds(
                    bounds: LatLngBounds(
                      const LatLng(40.48, 0.12),
                      const LatLng(42.90, 3.35),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  minZoom: 5.8,
                  maxZoom: 9.5,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate: AppConstants.cartoLightUrl,
                    subdomains: AppConstants.cartoSubdomains,
                    userAgentPackageName: 'cat.meteo.radarcat',
                  ),
                  MarkerLayer(
                    markers: [
                      for (final pt in skyMarkers)
                        Marker(
                          point: LatLng(pt.lat, pt.lon),
                          width: 32,
                          height: 32,
                          child: Image.network(
                            WeatherSymbolHelper.getEstatCelUrl(pt.code),
                            errorBuilder: (_, _, _) => Icon(
                              WeatherSymbolHelper.getFallbackIcon(pt.code),
                              color: Colors.amber,
                              size: 22,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodPill(String title, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF007AFF) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: active ? Colors.white : Colors.white60,
            fontSize: 11.5,
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildVariablesCards(GeneralForecastVariables vars) {
    final sections = [
      if (vars.skyState != null && vars.skyState!.isNotEmpty)
        (
          title: 'Estat del cel',
          icon: CupertinoIcons.cloud_sun_fill,
          color: const Color(0xFF60A5FA),
          content: vars.skyState!,
        ),
      if (vars.precipitation != null && vars.precipitation!.isNotEmpty)
        (
          title: 'Precipitacions',
          icon: CupertinoIcons.cloud_rain_fill,
          color: const Color(0xFF38BDF8),
          content: vars.precipitation!,
        ),
      if (vars.temperature != null && vars.temperature!.isNotEmpty)
        (
          title: 'Temperatures',
          icon: CupertinoIcons.thermometer,
          color: const Color(0xFFFB923C),
          content: vars.temperature!,
        ),
      if (vars.visibility != null && vars.visibility!.isNotEmpty)
        (
          title: 'Visibilitat',
          icon: CupertinoIcons.eye_fill,
          color: const Color(0xFFA78BFA),
          content: vars.visibility!,
        ),
      if (vars.wind != null && vars.wind!.isNotEmpty)
        (
          title: 'Vent',
          icon: CupertinoIcons.wind,
          color: const Color(0xFF34D399),
          content: vars.wind!,
        ),
    ];

    return Column(
      children: [
        for (final sec in sections) ...[
          CupertinoGlassContainer(
            borderRadius: 18,
            blurSigma: 14,
            backgroundColor: const Color(0x35182438),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: sec.color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(sec.icon, color: sec.color, size: 16),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      sec.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  sec.content,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildMunicipalShortcutSection() {
    final topCities = [
      CataloniaCitiesDataSource.cities.firstWhere((c) => c.name == 'Barcelona'),
      CataloniaCitiesDataSource.cities.firstWhere((c) => c.name == 'Girona'),
      CataloniaCitiesDataSource.cities.firstWhere((c) => c.name == 'Tarragona'),
      CataloniaCitiesDataSource.cities.firstWhere((c) => c.name == 'Lleida'),
      CataloniaCitiesDataSource.cities.firstWhere((c) => c.name == 'Vic'),
      CataloniaCitiesDataSource.cities.firstWhere((c) => c.name == 'Puigcerdà'),
    ];

    return CupertinoGlassContainer(
      borderRadius: 18,
      blurSigma: 14,
      backgroundColor: const Color(0x30182438),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                CupertinoIcons.building_2_fill,
                color: Color(0xFF007AFF),
                size: 16,
              ),
              SizedBox(width: 6),
              Text(
                'Predicció Municipal Ràpida',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: topCities.map((city) {
              return BouncyPressable(
                onTap: () => _openMunicipality(city),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0x35007AFF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.35),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    city.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
