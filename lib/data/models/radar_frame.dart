import 'package:intl/intl.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/geo_math.dart';

class RadarFrame {
  final DateTime dateUtc;

  const RadarFrame(this.dateUtc);

  DateTime get dateLocal => dateUtc.toLocal();

  String get formattedDisplay {
    final f = DateFormat('dd/MM/yyyy HH:mm');
    return f.format(dateLocal);
  }

  String get formattedTimeOnly {
    final f = DateFormat('HH:mm');
    return f.format(dateLocal);
  }

  /// Builds the parameterized TileLayer URL template for Meteocat rain.
  String get rainTileUrlTemplate {
    return GeoMath.formatTemplateDate(AppConstants.rainUrlTemplate, dateUtc);
  }

  /// Builds the parameterized TileLayer URL template for Meteocat snow.
  String get snowTileUrlTemplate {
    return GeoMath.formatTemplateDate(AppConstants.snowUrlTemplate, dateUtc);
  }

  /// Formats the ISO string rounded for EUMETSAT satellite WMS TIME parameter.
  String get eumetsatIsoTime {
    final rounded = GeoMath.roundDownToInterval(dateUtc, AppConstants.satelliteStepMinutes);
    return rounded.toIso8601String().replaceAll(RegExp(r'\.\d{3}Z$'), 'Z');
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RadarFrame &&
          runtimeType == other.runtimeType &&
          dateUtc.millisecondsSinceEpoch == other.dateUtc.millisecondsSinceEpoch;

  @override
  int get hashCode => dateUtc.millisecondsSinceEpoch.hashCode;
}
