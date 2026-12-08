import 'dart:async';
import 'dart:io';

import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:geolocator/geolocator.dart';
import 'package:internet_state_manager/internet_state_manager.dart';
import 'package:muslim/core/di/service_locator.dart';
import 'package:muslim/core/service/location_service.dart';
import 'package:muslim/core/utils/app_logger.dart';
import 'package:muslim/features/prayer_times/domain/entities/local_prayer_times.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_calculation_settings.dart';
import 'package:muslim/features/prayer_times/domain/services/prayer_calculator.dart';
import 'package:muslim/features/prayer_times/presentation/helper/notification_constants.dart';
import 'package:muslim/features/settings/data/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract class PrayerTimesLocalDataSource {
  /// Kept for backward compatibility with existing callers.
  /// Prefer [getDailyPrayerTimes] / [getMonthlyPrayerTimes] for type safety.
  Future<dynamic> getPrayerTimes({
    required bool isArabic,
    bool forMonth = false,
    bool useLocation = true,
    Coordinates? coordinates,
  });

  Future<LocalPrayerTimes> getDailyPrayerTimes({
    required bool isArabic,
    bool useLocation = true,
    Coordinates? coordinates,
  });

  Future<List<LocalPrayerTimes>> getMonthlyPrayerTimes({
    required bool isArabic,
    bool useLocation = true,
    Coordinates? coordinates,
  });

  Future<LocalPrayerTimes> getPrayerTimesForDate(
    Coordinates coordinates,
    DateTime date, {
    String? cityName,
  });

  Future<Coordinates?> getCachedCoordinates();
}

class PrayerTimesLocalDataSourceImpl implements PrayerTimesLocalDataSource {
  PrayerTimesLocalDataSourceImpl({
    SettingsService? settingsService,
    LocationService? locationService,
    PrayerCalculator? calculator,
  }) : _settingsService = settingsService ??
            (getIt.isRegistered<SettingsService>()
                ? getIt<SettingsService>()
                : SettingsService()),
       _locationService = locationService ??
            (getIt.isRegistered<LocationService>()
                ? getIt<LocationService>()
                : LocationService()),
       _calculator = calculator ?? const PrayerCalculator();

  final SettingsService _settingsService;
  final LocationService _locationService;
  final PrayerCalculator _calculator;

  static const String _latitudeKey = 'lat';
  static const String _longitudeKey = 'lng';
  static const String _lastUpdatedKey = 'last_updated';
  static const String _cityNameKey = 'city_name';

  static final Coordinates _cairoCoordinates = Coordinates(30.0444, 31.2357);

  @override
  Future<dynamic> getPrayerTimes({
    required bool isArabic,
    bool forMonth = false,
    bool useLocation = true,
    Coordinates? coordinates,
  }) {
    if (forMonth) {
      return getMonthlyPrayerTimes(
        isArabic: isArabic,
        useLocation: useLocation,
        coordinates: coordinates,
      );
    }
    return getDailyPrayerTimes(
      isArabic: isArabic,
      useLocation: useLocation,
      coordinates: coordinates,
    );
  }

  @override
  Future<LocalPrayerTimes> getDailyPrayerTimes({
    required bool isArabic,
    bool useLocation = true,
    Coordinates? coordinates,
  }) async {
    try {
      final resolved = await _resolveCoordinatesAndCityName(
        isArabic: isArabic,
        useLocation: useLocation,
        coordinates: coordinates,
      );

      return await _calculatePrayerTimes(
        resolved.coordinates,
        cityName: resolved.cityName,
      );
    } on Object catch (error) {
      logError('خطأ في الحصول على مواقيت الصلاة', error);
      return _getDefaultPrayerTimes(isArabic: isArabic);
    }
  }

  @override
  Future<List<LocalPrayerTimes>> getMonthlyPrayerTimes({
    required bool isArabic,
    bool useLocation = true,
    Coordinates? coordinates,
  }) async {
    try {
      final resolved = await _resolveCoordinatesAndCityName(
        isArabic: isArabic,
        useLocation: useLocation,
        coordinates: coordinates,
      );

      return await _calculateMonthlyPrayerTimes(
        resolved.coordinates,
        cityName: resolved.cityName,
      );
    } on Object catch (error) {
      logError('خطأ في الحصول على مواقيت الصلاة', error);
      return [await _getDefaultPrayerTimes(isArabic: isArabic)];
    }
  }

  /// Resolves location and city name according to requirements:
  /// 1. If internet is available: wait for city name to load via geocoding.
  /// 2. If no internet: fetch from cache.
  /// 3. If cache is empty: fallback to Cairo.
  Future<_ResolvedLocation> _resolveCoordinatesAndCityName({
    required bool isArabic,
    required bool useLocation,
    Coordinates? coordinates,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final hasInternet = await _hasInternetConnection();

    // 1. Resolve coordinates (GPS works offline too when permission is granted)
    var targetCoords = coordinates;

    if (targetCoords == null && useLocation) {
      if (await _settingsService.getAutoLocationEnabled()) {
        try {
          final position = await _getCurrentPosition();
          if (position != null) {
            targetCoords = Coordinates(position.latitude, position.longitude);
          }
        } on Object catch (e) {
          logWarning('تعذر تحديد موقع GPS: $e');
        }
      }
    }

    // 2. If we have coordinates, resolve city name (geocoding only when online)
    if (targetCoords != null) {
      String? cityName;
      if (hasInternet) {
        try {
          cityName = await _geocodeCityName(targetCoords, isArabic);
        } on Object catch (e) {
          logWarning('فشل geocoding أثناء توفر الإنترنت: $e');
        }
      }

      // If geocoding didn't return a city, retain previously cached city or localized fallback
      final cachedCity = (await _getCachedLocation(prefs, isArabic))?.cityName;
      final effectiveCity = (cityName != null && cityName.trim().isNotEmpty)
          ? cityName.trim()
          : (cachedCity != null && cachedCity.isNotEmpty)
              ? cachedCity
              : (isArabic ? 'موقعي الحالي' : 'Current Location');

      final previousCoords = await getCachedCoordinates();
      if (previousCoords != null) {
        final distanceKm = PrayerCalculator.distanceKm(
          previousCoords,
          targetCoords,
        );
        if (distanceKm >= NotificationConstants.travelThresholdKm) {
          logInfo(
            '✈️ تم رصد تغيير الموقع بمقدار ${distanceKm.toStringAsFixed(1)} كم — سيتم تحديث جدول الأذان تلقائيًا',
          );
        }
      }

      await _cacheCoordinates(prefs, targetCoords.latitude, targetCoords.longitude);
      await prefs.setString(_cityNameKey, effectiveCity);
      await prefs.setString('${_cityNameKey}_${isArabic ? "ar" : "en"}', effectiveCity);

      logSuccess('🏙️ تم اعتماد إحداثيات وموقع الصلاة: $effectiveCity (${targetCoords.latitude}, ${targetCoords.longitude})');
      return _ResolvedLocation(coordinates: targetCoords, cityName: effectiveCity);
    }

    // 3. If GPS was unavailable or not permitted: fallback to cache, else Cairo
    final cached = await _getCachedLocation(prefs, isArabic);
    if (cached != null) {
      logInfo('📦 الرجوع إلى الكاش لعدم اكتمال بيانات الموقع الجديد: ${cached.cityName}');
      return cached;
    }

    logWarning('⚠️ تعذر تحديد الموقع والكاش فارغ — الرجوع إلى القاهرة');
    final cairo = _getCairoLocation(isArabic);
    await _cacheCoordinates(
      prefs,
      cairo.coordinates.latitude,
      cairo.coordinates.longitude,
    );
    await prefs.setString(_cityNameKey, cairo.cityName);
    await prefs.setString(
      '${_cityNameKey}_${isArabic ? "ar" : "en"}',
      cairo.cityName,
    );
    return cairo;
  }

  Future<bool> _hasInternetConnection() async {
    try {
      final result = await InternetAddress.lookup('google.com')
          .timeout(const Duration(seconds: 3));
      if (result.isNotEmpty && result[0].rawAddress.isNotEmpty) {
        return true;
      }
    } on Object catch (_) {}

    try {
      return await InternetStateManagerInitializer.checkConnection()
          .timeout(const Duration(seconds: 2));
    } on Object catch (_) {
      return false;
    }
  }

  Future<String?> _geocodeCityName(Coordinates coords, bool isArabic) async {
    try {
      final geocoding = geo.Geocoding();
      final placemarks = await geocoding.placemarkFromCoordinates(
        coords.latitude,
        coords.longitude,
        locale: Locale(isArabic ? 'ar' : 'en'),
      ).timeout(const Duration(seconds: 10));

      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        await _suggestCalculationMethodIfUnset(place.isoCountryCode);
        final city = (place.locality?.isNotEmpty ?? false)
            ? place.locality
            : (place.subAdministrativeArea?.isNotEmpty ?? false)
                ? place.subAdministrativeArea
                : (place.administrativeArea?.isNotEmpty ?? false)
                    ? place.administrativeArea
                    : null;
        if (city != null && city.trim().isNotEmpty) {
          return city.trim();
        }
      }
    } on Object catch (e) {
      logWarning('فشل _geocodeCityName: $e');
    }
    return null;
  }

  Future<_ResolvedLocation?> _getCachedLocation(
    SharedPreferences prefs,
    bool isArabic,
  ) async {
    final lat = prefs.getDouble(_latitudeKey);
    final lng = prefs.getDouble(_longitudeKey);
    final cityLocaleKey = '${_cityNameKey}_${isArabic ? "ar" : "en"}';
    final city = prefs.getString(cityLocaleKey) ?? prefs.getString(_cityNameKey);

    if (lat != null && lng != null && city != null && city.trim().isNotEmpty) {
      return _ResolvedLocation(
        coordinates: Coordinates(lat, lng),
        cityName: city.trim(),
      );
    }
    return null;
  }

  _ResolvedLocation _getCairoLocation(bool isArabic) => _ResolvedLocation(
    coordinates: _cairoCoordinates,
    cityName: isArabic ? 'القاهرة' : 'Cairo',
  );

  @override
  Future<LocalPrayerTimes> getPrayerTimesForDate(
    Coordinates coordinates,
    DateTime date, {
    String? cityName,
  }) async {
    var city = cityName;
    if (city == null) {
      final prefs = await SharedPreferences.getInstance();
      city = prefs.getString(_cityNameKey) ?? 'القاهرة';
    }
    return _calculatePrayerTimes(coordinates, date: date, cityName: city);
  }

  Future<void> _suggestCalculationMethodIfUnset(String? isoCountryCode) async {
    if (isoCountryCode == null || isoCountryCode.isEmpty) return;
    try {
      final userSet = await _settingsService.hasUserSetCalculationMethod();
      if (userSet) return;
      final suggested = CalculationMethodType.suggestForCountryCode(
        isoCountryCode,
      );
      final current = await _settingsService.getPrayerCalculationSettings();
      if (current.method != suggested) {
        await _settingsService.savePrayerCalculationSettings(
          current.copyWith(method: suggested),
          markMethodAsUserSet: false,
        );
      }
    } on Object catch (_) {}
  }

  Future<LocalPrayerTimes> _calculatePrayerTimes(
    Coordinates coordinates, {
    DateTime? date,
    String? cityName,
  }) async {
    final settings = await _settingsService.getPrayerCalculationSettings();
    final targetDate = date ?? DateTime.now();
    return _calculator
        .calculate(coordinates, targetDate, settings)
        .toLocalPrayerTimes(cityName: cityName ?? 'القاهرة');
  }

  Future<List<LocalPrayerTimes>> _calculateMonthlyPrayerTimes(
    Coordinates coordinates, {
    String? cityName,
  }) async {
    final settings = await _settingsService.getPrayerCalculationSettings();
    final now = DateTime.now();
    final daysInMonth = DateUtils.getDaysInMonth(now.year, now.month);
    final effectiveCity = cityName ?? 'القاهرة';

    return List.generate(daysInMonth, (index) {
      final date = DateTime(now.year, now.month, index + 1);
      return _calculator
          .calculate(coordinates, date, settings)
          .toLocalPrayerTimes(cityName: effectiveCity);
    });
  }

  Future<LocalPrayerTimes> _getDefaultPrayerTimes({bool isArabic = true}) =>
      _calculatePrayerTimes(
        _cairoCoordinates,
        date: DateTime.now(),
        cityName: isArabic ? 'القاهرة' : 'Cairo',
      );

  @override
  Future<Coordinates?> getCachedCoordinates() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble(_latitudeKey);
    final lng = prefs.getDouble(_longitudeKey);
    if (lat == null || lng == null) return null;
    return Coordinates(lat, lng);
  }

  Future<Position?> _getCurrentPosition() async {
    final position = await _locationService.getCurrentLocate();
    if (position != null) return position;

    try {
      final lastKnown = await _locationService.getLastKnownPosition();
      if (lastKnown != null) return lastKnown;
    } on Object catch (_) {}

    return null;
  }

  Future<void> _cacheCoordinates(
    SharedPreferences prefs,
    double latitude,
    double longitude,
  ) async {
    await prefs.setDouble(_latitudeKey, latitude);
    await prefs.setDouble(_longitudeKey, longitude);
    await prefs.setInt(_lastUpdatedKey, DateTime.now().millisecondsSinceEpoch);
  }
}

class _ResolvedLocation {
  const _ResolvedLocation({required this.coordinates, required this.cityName});

  final Coordinates coordinates;
  final String cityName;
}
