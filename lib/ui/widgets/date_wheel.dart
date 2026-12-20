// 날짜·시각 고르기 바퀴(iOS 기본 바퀴 — CupertinoDatePicker를 앱 글자·색으로 감쌈). 높이 고정(기본 168)이라 시트가 출렁이지 않는다.
// - withTime: true면 '1월 15일 금 | 14 | 30'(24시간제, 5분 단위), false면 '2027년 | 1월 | 15일'. timeOnly면 '14 | 30'.
// - 처음 값의 분은 5분 단위로 내림(바퀴 규칙). 값이 바뀔 때마다 onChanged — 저장은 부른 쪽이 한다.
// 화면 파일(lib/features)은 cupertino를 직접 쓰지 않고 이 위젯만 쓴다.
import 'package:flutter/cupertino.dart';

import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';

/// 바퀴의 분 단위
const int kWheelMinuteStep = 5;

/// 분을 바퀴 단위로 내린다(초 이하는 버림)
DateTime wheelFloor(DateTime d) => DateTime(d.year, d.month, d.day, d.hour, d.minute - d.minute % kWheelMinuteStep);

class DateWheel extends StatelessWidget {
  const DateWheel({super.key, required this.initial, required this.onChanged, this.withTime = true, this.timeOnly = false, this.height = 168, this.semanticsLabel});

  final DateTime initial;
  final ValueChanged<DateTime> onChanged;
  final bool withTime;

  /// 시각만('14 | 30', 따로 다니는 시간)
  final bool timeOnly;
  final double height;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Semantics(
      container: true,
      label: semanticsLabel,
      child: SizedBox(
        height: height,
        child: CupertinoTheme(
          data: CupertinoThemeData(
            brightness: c.isDark ? Brightness.dark : Brightness.light,
            primaryColor: c.accent,
            textTheme: CupertinoTextThemeData(dateTimePickerTextStyle: t.title2.copyWith(color: c.text1, fontWeight: FontWeight.w500)),
          ),
          child: CupertinoDatePicker(
            mode: timeOnly ? CupertinoDatePickerMode.time : (withTime ? CupertinoDatePickerMode.dateAndTime : CupertinoDatePickerMode.date),
            use24hFormat: true,
            minuteInterval: withTime || timeOnly ? kWheelMinuteStep : 1,
            initialDateTime: withTime || timeOnly ? wheelFloor(initial) : DateTime(initial.year, initial.month, initial.day),
            onDateTimeChanged: onChanged,
          ),
        ),
      ),
    );
  }
}
