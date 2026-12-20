// 앱에서만 쓰는 아이콘(웹 ui/icons.tsx에 없어 icon_data.g.dart에 들어오지 않는 것). 손으로 더한다.
// 모양은 Lucide(https://lucide.dev)의 같은 이름 아이콘(ISC License — 저작권 고지는 icon_data.g.dart 머리와 같다). rect는 path로 바꿨다.
// TripinIcon·paintIcon이 icon_data.g.dart에서 못 찾은 이름을 여기서 찾는다.
import 'icon_data.g.dart' show IconPiece;

const _speaker =
    'M11 4.702a.705.705 0 0 0-1.203-.498L6.413 7.587A1.4 1.4 0 0 1 5.416 8H3a1 1 0 0 0-1 1v6a1 1 0 0 0 1 1h2.416a1.4 1.4 0 0 1 .997.413l3.383 3.384A.705.705 0 0 0 11 19.298z';

const Map<String, List<IconPiece>> kExtraIconData = {
  'pause': [
    IconPiece('M15 3h3a1 1 0 0 1 1 1v16a1 1 0 0 1-1 1h-3a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1Z'),
    IconPiece('M6 3h3a1 1 0 0 1 1 1v16a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1Z'),
  ],
  'volume-2': [
    IconPiece(_speaker),
    IconPiece('M16 9a5 5 0 0 1 0 6'),
    IconPiece('M19.364 18.364a9 9 0 0 0 0-12.728'),
  ],
  'volume-x': [
    IconPiece(_speaker),
    IconPiece('M22 9l-6 6'),
    IconPiece('M16 9l6 6'),
  ],
  'plane': [
    IconPiece('M17.8 19.2 16 11l3.5-3.5C21 6 21.5 4 21 3c-1-.5-3 0-4.5 1.5L13 8 4.8 6.2c-.5-.1-.9.1-1.1.5l-.3.5c-.2.5-.1 1 .3 1.3L9 12l-2 3H4l-1 1 3 2 2 3 1-1v-3l3-2 3.5 5.3c.3.4.8.5 1.3.3l.5-.2c.4-.3.6-.7.5-1.2z'),
  ],
  'clipboard': [
    IconPiece('M9 2h6a1 1 0 0 1 1 1v2a1 1 0 0 1-1 1H9a1 1 0 0 1-1-1V3a1 1 0 0 1 1-1Z'),
    IconPiece('M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2'),
  ],
};

/// 앱에서만 쓰는 아이콘 이름
abstract final class TX {
  static const pause = 'pause';
  static const soundOn = 'volume-2';
  static const soundOff = 'volume-x';
  static const plane = 'plane';
  static const clipboard = 'clipboard';
}
