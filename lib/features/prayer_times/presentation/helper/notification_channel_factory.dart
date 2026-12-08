import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:muslim/features/prayer_times/presentation/helper/notification_constants.dart';

/// Creates the primary full-azan prayer notification channel.
NotificationChannel createPrayerChannel() => NotificationChannel(
  channelKey: NotificationConstants.prayerAzanFullChannelKey,
  channelName: NotificationConstants.prayerAzanFullChannelName,
  channelDescription: NotificationConstants.prayerAzanFullChannelDescription,
  defaultColor: NotificationConstants.prayerChannelColor,
  ledColor: NotificationConstants.ledColor,
  importance: NotificationImportance.Max,
  playSound: true,
  enableVibration: false,
  enableLights: true,
  locked: false,
  defaultRingtoneType: DefaultRingtoneType.Alarm,
  soundSource: NotificationConstants.prayerSoundSource,
  icon: NotificationConstants.notificationIcon,
  onlyAlertOnce: true,
);

/// Creates the short-alert prayer notification channel.
NotificationChannel createShortPrayerChannel() => NotificationChannel(
  channelKey: NotificationConstants.prayerAzanShortChannelKey,
  channelName: NotificationConstants.prayerAzanShortChannelName,
  channelDescription: NotificationConstants.prayerAzanShortChannelDescription,
  defaultColor: NotificationConstants.prayerChannelColor,
  ledColor: NotificationConstants.ledColor,
  importance: NotificationImportance.Max,
  playSound: true,
  enableVibration: true,
  enableLights: true,
  locked: false,
  defaultRingtoneType: DefaultRingtoneType.Notification,
  soundSource: NotificationConstants.prayerShortSoundSource,
  icon: NotificationConstants.notificationIcon,
  onlyAlertOnce: true,
);

/// Creates the silent prayer notification channel.
NotificationChannel createSilentPrayerChannel() => NotificationChannel(
  channelKey: NotificationConstants.prayerSilentChannelKey,
  channelName: NotificationConstants.prayerSilentChannelName,
  channelDescription: NotificationConstants.prayerSilentChannelDescription,
  defaultColor: NotificationConstants.prayerChannelColor,
  ledColor: NotificationConstants.ledColor,
  importance: NotificationImportance.High,
  playSound: false,
  enableVibration: true,
  enableLights: true,
  locked: false,
  icon: NotificationConstants.notificationIcon,
  onlyAlertOnce: true,
);

/// Returns all v2 prayer notification channels.
List<NotificationChannel> createPrayerChannels() => [
  createPrayerChannel(),
  createShortPrayerChannel(),
  createSilentPrayerChannel(),
];

/// Removes the legacy v1 prayer channel if present on upgraded installs.
Future<void> removeLegacyPrayerChannel() async {
  try {
    await AwesomeNotifications().removeChannel(
      NotificationConstants.legacyPrayerChannelKey,
    );
  } on Object catch (_) {}
}
