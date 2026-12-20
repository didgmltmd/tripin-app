// 기기 알림(따로 다니다 다시 만날 시각 15분 전). 서버 푸시가 아니라 이 기기에서만 울린다(flutter_local_notifications).
// - 처음 걸 때 알림 권한을 묻는다(iOS·안드로이드 13+). 거절하면 false → 부른 쪽이 '설정에서 알림을 켜 주세요' 토스트.
// - 시각은 절대 시각(UTC)으로 건다: 여행지에서 기기 시간대가 바뀌어도 같은 순간에 울린다.
// - 로그아웃하면 모두 지운다(cancelAllMeetAlarms).
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// 알림 하나
typedef MeetAlarm = ({int id, DateTime at, String title, String body});

/// 알림 길(시험이 바꿔 끼움)
abstract class MeetAlarmPort {
  /// 걸었으면 true(권한 거절·실패면 false)
  Future<bool> schedule(MeetAlarm a);
  Future<void> cancel(int id);
  Future<void> cancelAll();
}

class _LocalAlarms implements MeetAlarmPort {
  final FlutterLocalNotificationsPlugin _p = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<bool> _init() async {
    if (_ready) return true;
    final ok = await _p.initialize(
      settings: const InitializationSettings(
        iOS: DarwinInitializationSettings(requestAlertPermission: false, requestSoundPermission: false, requestBadgePermission: false),
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _ready = ok ?? false;
    return _ready;
  }

  Future<bool> _permit() async {
    final ios = _p.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) return await ios.requestPermissions(alert: true, sound: true) ?? false;
    final android = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    return false;
  }

  @override
  Future<bool> schedule(MeetAlarm a) async {
    try {
      if (!await _init() || !await _permit()) return false;
      tzdata.initializeTimeZones(); // 여러 번 불러도 같은 표(UTC만 쓴다)
      await _p.zonedSchedule(
        id: a.id,
        scheduledDate: tz.TZDateTime.from(a.at.toUtc(), tz.UTC),
        notificationDetails: const NotificationDetails(
          iOS: DarwinNotificationDetails(),
          android: AndroidNotificationDetails('meet', '다시 만날 시각', channelDescription: '따로 다니다 다시 만날 시각을 알려 드려요', importance: Importance.high, priority: Priority.high),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: a.title,
        body: a.body,
      );
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> cancel(int id) async {
    try {
      if (await _init()) await _p.cancel(id: id);
    } on Object {
      // 할 일 없음
    }
  }

  @override
  Future<void> cancelAll() async {
    try {
      if (await _init()) await _p.cancelAll();
    } on Object {
      // 할 일 없음
    }
  }
}

/// 시험용으로 바꿀 수 있는 알림 길
@visibleForTesting
MeetAlarmPort? debugMeetAlarms;

MeetAlarmPort? _system;
MeetAlarmPort get meetAlarms => debugMeetAlarms ?? (_system ??= _LocalAlarms());
