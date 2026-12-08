import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_compass_v2/flutter_compass_v2.dart';
import 'package:geolocator/geolocator.dart';
import 'package:muslim/features/qiblah/data/models/qiblah_direction_model.dart';
import 'package:rxdart/rxdart.dart';

abstract class QiblahLocalDataSource {
  Stream<QiblahDirectionModel> get qiblahStream;
}

class QiblahLocalDataSourceImpl implements QiblahLocalDataSource {
  static const double _kaabaLatitudeRad = 21.422487 * math.pi / 180.0;
  static const double _kaabaLongitudeRad = 39.826206 * math.pi / 180.0;

  @override
  Stream<QiblahDirectionModel> get qiblahStream {
    final compassStream = FlutterCompass.events;
    if (compassStream == null) {
      return const Stream<QiblahDirectionModel>.empty();
    }

    final singlePositionStream = Geolocator.getPositionStream().transform(
      StreamTransformer<Position, Position>.fromHandlers(
        handleData: (position, sink) {
          sink
            ..add(position)
            ..close();
        },
      ),
    );

    return Rx.combineLatest2<CompassEvent, Position, QiblahDirectionModel>(
      compassStream,
      singlePositionStream,
      (event, position) {
        final offset = _getOffsetFromNorth(
          position.latitude,
          position.longitude,
        );
        final heading = event.heading ?? 0.0;
        final qiblah = heading + (360.0 - offset);
        return QiblahDirectionModel(
          qiblah: qiblah,
          direction: heading,
          offset: offset,
        );
      },
    );
  }

  static double _getOffsetFromNorth(
    double currentLatitude,
    double currentLongitude,
  ) {
    final laRad = currentLatitude * math.pi / 180.0;
    final loRad = currentLongitude * math.pi / 180.0;

    var toDegrees =
        math.atan(
          math.sin(_kaabaLongitudeRad - loRad) /
              ((math.cos(laRad) * math.tan(_kaabaLatitudeRad)) -
                  (math.sin(laRad) * math.cos(_kaabaLongitudeRad - loRad))),
        ) *
        180.0 /
        math.pi;

    const minLonRad = -math.pi + _kaabaLongitudeRad;
    if (laRad > _kaabaLatitudeRad) {
      if ((loRad > _kaabaLongitudeRad || loRad < minLonRad) &&
          toDegrees > 0.0 &&
          toDegrees <= 90.0) {
        toDegrees += 180.0;
      } else if (loRad <= _kaabaLongitudeRad &&
          loRad >= minLonRad &&
          toDegrees > -90.0 &&
          toDegrees < 0.0) {
        toDegrees += 180.0;
      }
    }
    if (laRad < _kaabaLatitudeRad) {
      if ((loRad > _kaabaLongitudeRad || loRad < minLonRad) &&
          toDegrees > 0.0 &&
          toDegrees < 90.0) {
        toDegrees += 180.0;
      }
      if (loRad <= _kaabaLongitudeRad &&
          loRad >= minLonRad &&
          toDegrees > -90.0 &&
          toDegrees <= 0.0) {
        toDegrees += 180.0;
      }
    }
    return toDegrees;
  }
}
