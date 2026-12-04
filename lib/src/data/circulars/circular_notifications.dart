import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import '../../domain/circulars/circular.dart';
import '../../domain/reminders/reminder_service.dart';
import '../reminders/local_reminder_service.dart';

abstract interface class CircularNotifications {
  Future<bool> requestPermission();
  Future<String> reconcile({
    required String profileId,
    required List<CircularEvent> events,
    required CircularPreferences preferences,
    required String ledger,
  });
  Future<void> cancel();
}

final class CircularAlarm {
  const CircularAlarm(this.event, this.when, this.id);
  final CircularEvent event;
  final tz.TZDateTime when;
  final int id;
}

/// Calendar arithmetic uses Rome components, never Duration(days) across DST.
List<CircularAlarm> planCircularAlarms({
  required List<CircularEvent> events,
  required CircularPreferences preferences,
  required DateTime now,
  required Map<String, Object?> ledger,
}) {
  if (!preferences.enabled) return [];
  final zone = tz.getLocation('Europe/Rome');
  final plans = <CircularAlarm>[];
  for (final event in events) {
    final date = event.startsAt;
    if (date == null || event.needsReview || event.cancelled) continue;
    final end = tz.TZDateTime(
      zone,
      date.year,
      date.month,
      date.day,
      event.hasTime ? date.hour : 23,
      event.hasTime ? date.minute : 59,
    );
    if (!end.isAfter(now)) continue;
    final previous = ledger[event.id];
    final old = previous is String ? DateTime.tryParse(previous) : null;
    // A previous scheduled instant in the past is considered delivered.
    // This also bounds late/catch-up alerts to one across sync and setting changes.
    if (old != null && !old.isAfter(now)) continue;
    var when = tz.TZDateTime(
      zone,
      date.year,
      date.month,
      date.day - preferences.advanceDays,
      event.hasTime ? date.hour : 9,
      event.hasTime ? date.minute : 0,
    );
    if (!when.isAfter(now)) {
      when = old != null && old.isAfter(now)
          ? tz.TZDateTime.from(old, zone)
          : tz.TZDateTime.from(now.add(const Duration(seconds: 5)), zone);
    }
    final id =
        200000000 +
        int.parse(circularHash(event.id).substring(0, 7), radix: 16);
    plans.add(CircularAlarm(event, when, id));
  }
  plans.sort((a, b) => a.when.compareTo(b.when));
  // Android supports more; cap avoids OS/vendor queue limits and replays on resume.
  return plans.take(256).toList();
}

final class LocalCircularNotifications implements CircularNotifications {
  LocalCircularNotifications(this.service, {DateTime Function()? now})
    : _now = now ?? DateTime.now;
  final LocalReminderService service;
  final DateTime Function() _now;
  Future<void> _tail = Future<void>.value();
  int _generation = 0;
  @override
  Future<bool> requestPermission() async =>
      await service.requestPermission() == ReminderPermissionStatus.granted;

  @override
  Future<void> cancel() async {
    _generation++;
    await _tail;
    await service.initialize();
    for (final request
        in await service.notificationPlugin.pendingNotificationRequests()) {
      if (request.payload?.startsWith('circular:') == true) {
        await service.notificationPlugin.cancel(id: request.id);
      }
    }
  }

  @override
  Future<String> reconcile({
    required String profileId,
    required List<CircularEvent> events,
    required CircularPreferences preferences,
    required String ledger,
  }) async {
    final generation = _generation;
    final operation = _tail.then(
      (_) => _reconcile(profileId, events, preferences, ledger, generation),
    );
    _tail = operation.then<void>((_) {}, onError: (_, _) {});
    return operation;
  }

  Future<String> _reconcile(
    String profileId,
    List<CircularEvent> events,
    CircularPreferences preferences,
    String ledger,
    int generation,
  ) async {
    await service.initialize();
    final decoded = jsonDecode(ledger) as Map<String, Object?>;
    final now = _now();
    final allowed =
        preferences.enabled &&
        await service.permissionStatus() == ReminderPermissionStatus.granted;
    final plan = planCircularAlarms(
      events: events,
      preferences: CircularPreferences(
        enabled: allowed,
        advanceDays: preferences.advanceDays,
      ),
      now: now,
      ledger: decoded,
    );
    final existing = await service.notificationPlugin
        .pendingNotificationRequests();
    if (generation != _generation) return ledger;
    final wanted = plan.map((p) => p.id).toSet();
    for (final request in existing) {
      if (request.payload?.startsWith('circular:') == true &&
          !wanted.contains(request.id)) {
        await service.notificationPlugin.cancel(id: request.id);
      }
    }
    const days = [
      'lunedì',
      'martedì',
      'mercoledì',
      'giovedì',
      'venerdì',
      'sabato',
      'domenica',
    ];
    const months = [
      'gennaio',
      'febbraio',
      'marzo',
      'aprile',
      'maggio',
      'giugno',
      'luglio',
      'agosto',
      'settembre',
      'ottobre',
      'novembre',
      'dicembre',
    ];
    final retained = <String, Object?>{
      for (final e in events)
        // Keep delivery history. A future alarm just cancelled on OFF or
        // permission denial must not be mistaken for a delivered one on ON.
        if (decoded[e.id] case final String instant
            when DateTime.tryParse(instant)?.isAfter(now) == false)
          e.id: instant,
    };
    for (final alarm in plan) {
      if (generation != _generation) return ledger;
      final date = alarm.event.startsAt!;
      final actual =
          '${days[date.weekday - 1]} ${date.day} ${months[date.month - 1]} ${date.year}';
      final time = alarm.event.hasTime
          ? ' alle ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}'
          : '';
      if (decoded[alarm.event.id] != alarm.when.toUtc().toIso8601String() ||
          !existing.any((r) => r.id == alarm.id)) {
        await service.notificationPlugin.zonedSchedule(
          id: alarm.id,
          title: 'DiarioUp · Circolari',
          body: '${alarm.event.topic.label} · scadenza $actual$time',
          scheduledDate: alarm.when,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'circular_reminders_v1',
              'Scadenze circolari',
              channelDescription:
                  'Date operative delle comunicazioni scolastiche',
              visibility: NotificationVisibility.private,
            ),
            iOS: DarwinNotificationDetails(
              threadIdentifier: 'circular_reminders',
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload:
              'circular:${circularHash(profileId)}:${circularHash(alarm.event.circularId)}',
        );
      }
      retained[alarm.event.id] = alarm.when.toUtc().toIso8601String();
    }
    return jsonEncode(retained);
  }
}
