import 'package:flutter_test/flutter_test.dart';
import 'package:radarcat/data/datasources/meteocat_historical_datasource.dart';
import 'package:radarcat/domain/entities/forecast_entities.dart';

void main() {
  group('MeteocatHistoricalDataSource', () {
    test('parseHistoricalRows aggregates multi-variable rows by date', () {
      final mockRows = [
        {
          'data_lectura': '2026-10-10T00:00:00.000',
          'codi_variable': '1000',
          'valor': '18.5',
        },
        {
          'data_lectura': '2026-10-10T00:00:00.000',
          'codi_variable': '1001',
          'valor': '24.2',
        },
        {
          'data_lectura': '2026-10-10T00:00:00.000',
          'codi_variable': '1002',
          'valor': '12.8',
        },
        {
          'data_lectura': '2026-10-10T00:00:00.000',
          'codi_variable': '1300',
          'valor': '4.6',
        },
        {
          'data_lectura': '2026-10-11T00:00:00.000',
          'codi_variable': '1000',
          'valor': '19.1',
        },
        {
          'data_lectura': '2026-10-11T00:00:00.000',
          'codi_variable': '1001',
          'valor': '25.0',
        },
        {
          'data_lectura': '2026-10-11T00:00:00.000',
          'codi_variable': '1002',
          'valor': '13.5',
        },
        {
          'data_lectura': '2026-10-11T00:00:00.000',
          'codi_variable': '1300',
          'valor': '0.0',
        },
      ];

      final days = MeteocatHistoricalDataSource.parseHistoricalRows(mockRows);

      expect(days.length, equals(2));

      final day1 = days[0];
      expect(day1.date.year, equals(2026));
      expect(day1.date.month, equals(10));
      expect(day1.date.day, equals(10));
      expect(day1.meanTemp, equals(18.5));
      expect(day1.maxTemp, equals(24.2));
      expect(day1.minTemp, equals(12.8));
      expect(day1.totalPrecipitationMm, equals(4.6));

      final day2 = days[1];
      expect(day2.meanTemp, equals(19.1));
      expect(day2.maxTemp, equals(25.0));
      expect(day2.minTemp, equals(13.5));
      expect(day2.totalPrecipitationMm, equals(0.0));
    });

    test('StationTimeRange definitions have correct label and days count', () {
      expect(StationTimeRange.oneDay.label, equals('1D'));
      expect(StationTimeRange.oneDay.days, equals(1));

      expect(StationTimeRange.oneWeek.label, equals('1S'));
      expect(StationTimeRange.oneWeek.days, equals(7));

      expect(StationTimeRange.oneMonth.label, equals('1M'));
      expect(StationTimeRange.oneMonth.days, equals(30));

      expect(StationTimeRange.threeMonths.label, equals('3M'));
      expect(StationTimeRange.threeMonths.days, equals(90));

      expect(StationTimeRange.nineMonths.label, equals('9M'));
      expect(StationTimeRange.nineMonths.days, equals(270));

      expect(StationTimeRange.oneYear.label, equals('1A'));
      expect(StationTimeRange.oneYear.days, equals(365));

      expect(StationTimeRange.twoYears.label, equals('2A'));
      expect(StationTimeRange.twoYears.days, equals(730));

      expect(StationTimeRange.fiveYears.label, equals('5A'));
      expect(StationTimeRange.fiveYears.days, equals(1825));
    });
  });
}
