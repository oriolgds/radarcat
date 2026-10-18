import 'package:intl/intl.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/geo_math.dart';

class RadarFrame {
  final DateTime dateUtc;
  final bool isPrediction;
  final DateTime? predictionBaseDateUtc;

  const RadarFrame(
    this.dateUtc, {
    this.isPrediction = false,
    this.predictionBaseDateUtc,
  });

  DateTime get dateLocal => dateUtc.toLocal();

  /// Difference in minutes between this prediction frame and the base observation frame.
  int? get predictionOffsetMinutes {
    if (!isPrediction || predictionBaseDateUtc == null) return null;
    return dateUtc.difference(predictionBaseDateUtc!).inMinutes;
  }

  String get formattedDisplay {
    final f = DateFormat('dd/MM HH:mm');
    return f.format(dateLocal);
  }

  String get formattedFull {
    final f = DateFormat('dd/MM/yyyy HH:mm');
    return f.format(dateLocal);
  }

  String get formattedTimeOnly {
    final f = DateFormat('HH:mm');
    return f.format(dateLocal);
  }

  /// Builds the parameterized TileLayer URL template for Meteocat rain.
  String get rainTileUrlTemplate {
    if (isPrediction && predictionBaseDateUtc != null) {
      return GeoMath.formatTemplateAdveccioDate(
        AppConstants.adveccioUrlTemplate,
        baseDateUtc: predictionBaseDateUtc!,
        targetDateUtc: dateUtc,
      );
    }
    return GeoMath.formatTemplateDate(AppConstants.rainUrlTemplate, dateUtc);
  }

  /// Builds the parameterized TileLayer URL template for Meteocat snow.
  String get snowTileUrlTemplate {
    return GeoMath.formatTemplateDate(AppConstants.snowUrlTemplate, dateUtc);
  }

  /// Builds the parameterized TileLayer URL template for Meteocat radar + llamps.
  String get radarLightningTileUrlTemplate {
    return GeoMath.formatTemplateDate(
      AppConstants.radarLlampsUrlTemplate,
      dateUtc,
    );
  }

  /// Builds the parameterized TileLayer URL template for Meteocat accumulated rain (1h).
  String get accumRainTileUrlTemplate {
    return GeoMath.formatTemplateDate(
      AppConstants.accumRainUrlTemplate,
      dateUtc,
    );
  }

  /// Formats the ISO string rounded for EUMETSAT satellite WMS TIME parameter.
  String get eumetsatIsoTime {
    final rounded = GeoMath.roundDownToInterval(
      dateUtc,
      AppConstants.satelliteStepMinutes,
    );
    return rounded.toIso8601String().replaceAll(RegExp(r'\.\d{3}Z$'), 'Z');
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RadarFrame &&
          runtimeType == other.runtimeType &&
          dateUtc.millisecondsSinceEpoch ==
              other.dateUtc.millisecondsSinceEpoch &&
          isPrediction == other.isPrediction &&
          predictionBaseDateUtc?.millisecondsSinceEpoch ==
              other.predictionBaseDateUtc?.millisecondsSinceEpoch;

  @override
  int get hashCode => Object.hash(
    dateUtc.millisecondsSinceEpoch,
    isPrediction,
    predictionBaseDateUtc?.millisecondsSinceEpoch,
  );
}
