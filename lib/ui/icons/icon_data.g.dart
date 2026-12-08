// 생성됨: tool/web_dump/dump.tsx — 손으로 고치지 않는다
// 출처: tripin-frontend src/ui/icons.tsx(ICON_DATA). circle·rect·line·polyline·polygon은 path로 바꿨다.
// 모양은 Lucide(https://lucide.dev)의 같은 이름 아이콘. 브랜드·여행 고유 아이콘(도리이 cat-sight)만 직접 그림.
//
// ISC License — Copyright (c) 2026 Lucide Icons and Contributors
// Permission to use, copy, modify, and/or distribute this software for any purpose with or without fee is
// hereby granted, provided that the above copyright notice and this permission notice appear in all copies.
// THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH REGARD TO THIS SOFTWARE
// INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
// ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE,
// DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN
// CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.

/// 아이콘 한 조각: SVG path(24 격자)와 채움 여부.
class IconPiece {
  const IconPiece(this.d, {this.fill = false});
  final String d;
  final bool fill;
}

/// 아이콘 이름 → 조각들(웹 ICON_DATA 순서 그대로).
const Map<String, List<IconPiece>> kIconData = {
  'back': [
    IconPiece('m15 18-6-6 6-6'),
  ],
  'close': [
    IconPiece('M18 6 6 18'),
    IconPiece('m6 6 12 12'),
  ],
  'more': [
    IconPiece('M11 12a1 1 0 1 0 2 0a1 1 0 1 0 -2 0Z'),
    IconPiece('M18 12a1 1 0 1 0 2 0a1 1 0 1 0 -2 0Z'),
    IconPiece('M4 12a1 1 0 1 0 2 0a1 1 0 1 0 -2 0Z'),
  ],
  'chevron-right': [
    IconPiece('m9 18 6-6-6-6'),
  ],
  'chevron-down': [
    IconPiece('m6 9 6 6 6-6'),
  ],
  'plus': [
    IconPiece('M5 12h14'),
    IconPiece('M12 5v14'),
  ],
  'minus': [
    IconPiece('M5 12h14'),
  ],
  'check': [
    IconPiece('M20 6 9 17l-5-5'),
  ],
  'check-circle': [
    IconPiece('M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z'),
    IconPiece('m16 9-5.5 5.5L8 12'),
  ],
  'external': [
    IconPiece('M15 3h6v6'),
    IconPiece('M10 14 21 3'),
    IconPiece('M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6'),
  ],
  'tab-places': [
    IconPiece('M18 8c0 3.613-3.869 7.429-5.393 8.795a1 1 0 01-1.214 0C9.87 15.429 6 11.613 6 8a6 6 0 0112 0'),
    IconPiece('M4.474 15h-.197a1 1 0 00-.969.753l-1.097 4.35a1.5 1.5 0 001.444 1.898L20.344 22a1.5 1.5 0 001.446-1.897l-1.098-4.35a1 1 0 00-.969-.753h-.197'),
    IconPiece('M10 8a2 2 0 1 0 4 0a2 2 0 1 0 -4 0Z'),
  ],
  'tab-trips': [
    IconPiece('M2 9a3 3 0 0 1 0 6v2a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-2a3 3 0 0 1 0-6V7a2 2 0 0 0-2-2H4a2 2 0 0 0-2 2Z'),
    IconPiece('M13 5v2'),
    IconPiece('M13 17v2'),
    IconPiece('M13 11v2'),
  ],
  'map': [
    IconPiece('M14.106 5.553a2 2 0 0 0 1.788 0l3.659-1.83A1 1 0 0 1 21 4.619v12.764a1 1 0 0 1-.553.894l-4.553 2.277a2 2 0 0 1-1.788 0l-4.212-2.106a2 2 0 0 0-1.788 0l-3.659 1.83A1 1 0 0 1 3 19.381V6.618a1 1 0 0 1 .553-.894l4.553-2.277a2 2 0 0 1 1.788 0z'),
    IconPiece('M15 5.764v15'),
    IconPiece('M9 3.236v15'),
  ],
  'list': [
    IconPiece('M3 5h.01'),
    IconPiece('M3 12h.01'),
    IconPiece('M3 19h.01'),
    IconPiece('M8 5h13'),
    IconPiece('M8 12h13'),
    IconPiece('M8 19h13'),
  ],
  'expand': [
    IconPiece('M15 3h6v6'),
    IconPiece('m21 3-7 7'),
    IconPiece('m3 21 7-7'),
    IconPiece('M9 21H3v-6'),
  ],
  'share': [
    IconPiece('M12 2v13'),
    IconPiece('m16 6-4-4-4 4'),
    IconPiece('M4 12v8a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8'),
  ],
  'copy': [
    IconPiece('M10 8h10a2 2 0 0 1 2 2v10a2 2 0 0 1 -2 2h-10a2 2 0 0 1 -2 -2v-10a2 2 0 0 1 2 -2Z'),
    IconPiece('M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2'),
  ],
  'link': [
    IconPiece('M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71'),
    IconPiece('M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71'),
  ],
  'send': [
    IconPiece('M14.536 21.686a.5.5 0 0 0 .937-.024l6.5-19a.496.496 0 0 0-.635-.635l-19 6.5a.5.5 0 0 0-.024.937l7.93 3.18a2 2 0 0 1 1.112 1.11z'),
    IconPiece('m21.854 2.147-10.94 10.939'),
  ],
  'directions': [
    IconPiece('M3 11L22 2L13 21L11 13L3 11Z'),
  ],
  'play': [
    IconPiece('M5 5a2 2 0 0 1 3.008-1.728l11.997 6.998a2 2 0 0 1 .003 3.458l-12 7A2 2 0 0 1 5 19z'),
  ],
  'reel': [
    IconPiece('M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-14a2 2 0 0 1 2 -2Z'),
    IconPiece('M9 9.003a1 1 0 0 1 1.517-.859l4.997 2.997a1 1 0 0 1 0 1.718l-4.997 2.997A1 1 0 0 1 9 14.996z'),
  ],
  'edit': [
    IconPiece('M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z'),
    IconPiece('m15 5 4 4'),
  ],
  'trash': [
    IconPiece('M10 11v6'),
    IconPiece('M14 11v6'),
    IconPiece('M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6'),
    IconPiece('M3 6h18'),
    IconPiece('M8 6V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2'),
  ],
  'logout': [
    IconPiece('m16 17 5-5-5-5'),
    IconPiece('M21 12H9'),
    IconPiece('M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4'),
  ],
  'address': [
    IconPiece('M20 10c0 4.993-5.539 10.193-7.399 11.799a1 1 0 0 1-1.202 0C9.539 20.193 4 14.993 4 10a8 8 0 0 1 16 0'),
    IconPiece('M9 10a3 3 0 1 0 6 0a3 3 0 1 0 -6 0Z'),
  ],
  'area': [
    IconPiece('M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z'),
    IconPiece('m16.24 7.76-1.804 5.411a2 2 0 0 1-1.265 1.265L7.76 16.24l1.804-5.411a2 2 0 0 1 1.265-1.265z'),
  ],
  'price': [
    IconPiece('M12 9.5V21m0-11.5L6 3m6 6.5L18 3'),
    IconPiece('M6 15h12'),
    IconPiece('M6 11h12'),
  ],
  'local-name': [
    IconPiece('m5 8 6 6'),
    IconPiece('m4 14 6-6 2-3'),
    IconPiece('M2 5h12'),
    IconPiece('M7 2h1'),
    IconPiece('m22 22-5-10-5 10'),
    IconPiece('M14 18h6'),
  ],
  'hours': [
    IconPiece('M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z'),
    IconPiece('M12 6v6l4 2'),
  ],
  'cat-restaurant': [
    IconPiece('M3 2v7c0 1.1.9 2 2 2h4a2 2 0 0 0 2-2V2'),
    IconPiece('M7 2v20'),
    IconPiece('M21 15V2a5 5 0 0 0-5 5v6c0 1.1.9 2 2 2h3Zm0 0v7'),
  ],
  'cat-cafe': [
    IconPiece('M10 2v2'),
    IconPiece('M14 2v2'),
    IconPiece('M16 8a1 1 0 0 1 1 1v8a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4V9a1 1 0 0 1 1-1h14a4 4 0 1 1 0 8h-1'),
    IconPiece('M6 2v2'),
  ],
  'cat-bar': [
    IconPiece('M8 22h8'),
    IconPiece('M7 10h10'),
    IconPiece('M12 15v7'),
    IconPiece('M12 15a5 5 0 0 0 5-5c0-2-.5-4-2-8H9c-1.5 4-2 6-2 8a5 5 0 0 0 5 5Z'),
  ],
  'cat-sight': [
    IconPiece('M3 6.5c3 .7 6 1 9 1s6-.3 9-1M5 10.5h14M7 7.3V21M17 7.3V21M12 7.6v2.9'),
  ],
  'cat-shopping': [
    IconPiece('M16 10a4 4 0 0 1-8 0'),
    IconPiece('M3.103 6.034h17.794'),
    IconPiece('M3.4 5.467a2 2 0 0 0-.4 1.2V20a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6.667a2 2 0 0 0-.4-1.2l-2-2.667A2 2 0 0 0 17 2H7a2 2 0 0 0-1.6.8z'),
  ],
  'cat-stay': [
    IconPiece('M2 4v16'),
    IconPiece('M2 8h18a2 2 0 0 1 2 2v10'),
    IconPiece('M2 17h20'),
    IconPiece('M6 8v9'),
  ],
  'cat-other': [
    IconPiece('M20 10c0 4.993-5.539 10.193-7.399 11.799a1 1 0 0 1-1.202 0C9.539 20.193 4 14.993 4 10a8 8 0 0 1 16 0'),
    IconPiece('M9 10a3 3 0 1 0 6 0a3 3 0 1 0 -6 0Z'),
  ],
  'walk': [
    IconPiece('M4 16v-2.38C4 11.5 2.97 10.5 3 8c.03-2.72 1.49-6 4.5-6C9.37 2 10 3.8 10 5.5c0 3.11-2 5.66-2 8.68V16a2 2 0 1 1-4 0Z'),
    IconPiece('M20 20v-2.38c0-2.12 1.03-3.12 1-5.62-.03-2.72-1.49-6-4.5-6C14.63 6 14 7.8 14 9.5c0 3.11 2 5.66 2 8.68V20a2 2 0 1 0 4 0Z'),
    IconPiece('M16 17h4'),
    IconPiece('M4 13h4'),
  ],
  'transit': [
    IconPiece('M8 3.1V7a4 4 0 0 0 8 0V3.1'),
    IconPiece('m9 15-1-1'),
    IconPiece('m15 15 1-1'),
    IconPiece('M9 19c-2.8 0-5-2.2-5-5v-4a8 8 0 0 1 16 0v4c0 2.8-2.2 5-5 5Z'),
    IconPiece('m8 19-2 3'),
    IconPiece('m16 19 2 3'),
  ],
  'free-time': [
    IconPiece('M10 2v2'),
    IconPiece('M14 2v2'),
    IconPiece('M16 8a1 1 0 0 1 1 1v8a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4V9a1 1 0 0 1 1-1h14a4 4 0 1 1 0 8h-1'),
    IconPiece('M6 2v2'),
  ],
  'warning': [
    IconPiece('m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3'),
    IconPiece('M12 9v4'),
    IconPiece('M12 17h.01'),
  ],
  'info': [
    IconPiece('M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z'),
    IconPiece('M12 16v-4'),
    IconPiece('M12 8h.01'),
  ],
  'error': [
    IconPiece('M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z'),
    IconPiece('M12 8L12 12'),
    IconPiece('M12 16L12.01 16'),
  ],
  'offline': [
    IconPiece('M12 20h.01'),
    IconPiece('M8.5 16.429a5 5 0 0 1 7 0'),
    IconPiece('M5 12.859a10 10 0 0 1 5.17-2.69'),
    IconPiece('M19 12.859a10 10 0 0 0-2.007-1.523'),
    IconPiece('M2 8.82a15 15 0 0 1 4.177-2.643'),
    IconPiece('M22 8.82a15 15 0 0 0-11.288-3.764'),
    IconPiece('m2 2 20 20'),
  ],
  'lock': [
    IconPiece('M5 11h14a2 2 0 0 1 2 2v7a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-7a2 2 0 0 1 2 -2Z'),
    IconPiece('M7 11V7a5 5 0 0 1 10 0v4'),
  ],
  'hourglass': [
    IconPiece('M5 22h14'),
    IconPiece('M5 2h14'),
    IconPiece('M17 22v-4.172a2 2 0 0 0-.586-1.414L12 12l-4.414 4.414A2 2 0 0 0 7 17.828V22'),
    IconPiece('M7 2v4.172a2 2 0 0 0 .586 1.414L12 12l4.414-4.414A2 2 0 0 0 17 6.172V2'),
  ],
  'thumbs-up': [
    IconPiece('M15 5.88 14 10h5.83a2 2 0 0 1 1.92 2.56l-2.33 8A2 2 0 0 1 17.5 22H4a2 2 0 0 1-2-2v-8a2 2 0 0 1 2-2h2.76a2 2 0 0 0 1.79-1.11L12 2a3.13 3.13 0 0 1 3 3.88Z'),
    IconPiece('M7 10v12'),
  ],
  'thumbs-down': [
    IconPiece('M9 18.12 10 14H4.17a2 2 0 0 1-1.92-2.56l2.33-8A2 2 0 0 1 6.5 2H20a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-2.76a2 2 0 0 0-1.79 1.11L12 22a3.13 3.13 0 0 1-3-3.88Z'),
    IconPiece('M17 14V2'),
  ],
  'star': [
    IconPiece('M11.525 2.295a.53.53 0 0 1 .95 0l2.31 4.679a2.123 2.123 0 0 0 1.595 1.16l5.166.756a.53.53 0 0 1 .294.904l-3.736 3.638a2.123 2.123 0 0 0-.611 1.878l.882 5.14a.53.53 0 0 1-.771.56l-4.618-2.428a2.122 2.122 0 0 0-1.973 0L6.396 21.01a.53.53 0 0 1-.77-.56l.881-5.139a2.122 2.122 0 0 0-.611-1.879L2.16 9.795a.53.53 0 0 1 .294-.906l5.165-.755a2.122 2.122 0 0 0 1.597-1.16z'),
  ],
  'calendar': [
    IconPiece('M8 2v3'),
    IconPiece('M16 2v3'),
    IconPiece('M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-14a2 2 0 0 1 2 -2Z'),
    IconPiece('M3 9h18'),
  ],
  'users': [
    IconPiece('M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2'),
    IconPiece('M16 3.128a4 4 0 0 1 0 7.744'),
    IconPiece('M22 21v-2a4 4 0 0 0-3-3.87'),
    IconPiece('M5 7a4 4 0 1 0 8 0a4 4 0 1 0 -8 0Z'),
  ],
  'user-plus': [
    IconPiece('M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2'),
    IconPiece('M5 7a4 4 0 1 0 8 0a4 4 0 1 0 -8 0Z'),
    IconPiece('M19 8L19 14'),
    IconPiece('M22 11L16 11'),
  ],
  'user': [
    IconPiece('M19 21v-2a4 4 0 0 0-4-4H9a4 4 0 0 0-4 4v2'),
    IconPiece('M8 7a4 4 0 1 0 8 0a4 4 0 1 0 -8 0Z'),
  ],
  'bell': [
    IconPiece('M10.268 21a2 2 0 0 0 3.464 0'),
    IconPiece('M3.262 15.326A1 1 0 0 0 4 17h16a1 1 0 0 0 .74-1.673C19.41 13.956 18 12.499 18 8A6 6 0 0 0 6 8c0 4.499-1.411 5.956-2.738 7.326'),
  ],
  'download': [
    IconPiece('M12 15V3'),
    IconPiece('M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4'),
    IconPiece('m7 10 5 5 5-5'),
  ],
  'image': [
    IconPiece('M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-14a2 2 0 0 1 2 -2Z'),
    IconPiece('M7 9a2 2 0 1 0 4 0a2 2 0 1 0 -4 0Z'),
    IconPiece('m21 15-3.086-3.086a2 2 0 0 0-2.828 0L6 21'),
  ],
  'message': [
    IconPiece('M2.992 16.342a2 2 0 0 1 .094 1.167l-1.065 3.29a1 1 0 0 0 1.236 1.168l3.413-.998a2 2 0 0 1 1.099.092 10 10 0 1 0-4.777-4.719'),
  ],
  'wallet': [
    IconPiece('M19 7V4a1 1 0 0 0-1-1H5a2 2 0 0 0 0 4h15a1 1 0 0 1 1 1v4h-3a2 2 0 0 0 0 4h3a1 1 0 0 0 1-1v-2a1 1 0 0 0-1-1'),
    IconPiece('M3 5v14a2 2 0 0 0 2 2h15a1 1 0 0 0 1-1v-4'),
  ],
  'split': [
    IconPiece('M16 3h5v5'),
    IconPiece('M8 3H3v5'),
    IconPiece('M12 22v-8.3a4 4 0 0 0-1.172-2.872L3 3'),
    IconPiece('m15 9 6-6'),
  ],
  'calendar-clock': [
    IconPiece('M16 14v2.2l1.6 1'),
    IconPiece('M16 2v3'),
    IconPiece('M21 7.338V5a2 2 0 00-2-2H5a2 2 0 00-2 2v14a2 2 0 002 2h2.338'),
    IconPiece('M3 9h5.859'),
    IconPiece('M8 2v3'),
    IconPiece('M10 16a6 6 0 1 0 12 0a6 6 0 1 0 -12 0Z'),
  ],
  'list-checks': [
    IconPiece('M13 5h8'),
    IconPiece('M13 12h8'),
    IconPiece('M13 19h8'),
    IconPiece('m3 17 2 2 4-4'),
    IconPiece('m3 7 2 2 4-4'),
  ],
  'route': [
    IconPiece('M3 19a3 3 0 1 0 6 0a3 3 0 1 0 -6 0Z'),
    IconPiece('M9 19h8.5a3.5 3.5 0 0 0 0-7h-11a3.5 3.5 0 0 1 0-7H15'),
    IconPiece('M15 5a3 3 0 1 0 6 0a3 3 0 1 0 -6 0Z'),
  ],
  'globe': [
    IconPiece('M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z'),
    IconPiece('M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20'),
    IconPiece('M2 12h20'),
  ],
  'pace': [
    IconPiece('m12 14 4-4'),
    IconPiece('M3.34 19a10 10 0 1 1 17.32 0'),
  ],
  'heart': [
    IconPiece('M2 9.5a5.5 5.5 0 0 1 9.591-3.676.56.56 0 0 0 .818 0A5.49 5.49 0 0 1 22 9.5c0 2.29-1.5 4-3 5.5l-5.492 5.313a2 2 0 0 1-3 .019L5 15c-1.5-1.5-3-3.2-3-5.5'),
  ],
};

/// 아이콘 이름 상수(웹 IconName).
abstract final class TI {
  static const back = 'back';
  static const close = 'close';
  static const more = 'more';
  static const chevronRight = 'chevron-right';
  static const chevronDown = 'chevron-down';
  static const plus = 'plus';
  static const minus = 'minus';
  static const check = 'check';
  static const checkCircle = 'check-circle';
  static const externalIcon = 'external';
  static const tabPlaces = 'tab-places';
  static const tabTrips = 'tab-trips';
  static const map = 'map';
  static const list = 'list';
  static const expand = 'expand';
  static const share = 'share';
  static const copy = 'copy';
  static const link = 'link';
  static const send = 'send';
  static const directions = 'directions';
  static const play = 'play';
  static const reel = 'reel';
  static const edit = 'edit';
  static const trash = 'trash';
  static const logout = 'logout';
  static const address = 'address';
  static const area = 'area';
  static const price = 'price';
  static const localName = 'local-name';
  static const hours = 'hours';
  static const catRestaurant = 'cat-restaurant';
  static const catCafe = 'cat-cafe';
  static const catBar = 'cat-bar';
  static const catSight = 'cat-sight';
  static const catShopping = 'cat-shopping';
  static const catStay = 'cat-stay';
  static const catOther = 'cat-other';
  static const walk = 'walk';
  static const transit = 'transit';
  static const freeTime = 'free-time';
  static const warning = 'warning';
  static const info = 'info';
  static const error = 'error';
  static const offline = 'offline';
  static const lock = 'lock';
  static const hourglass = 'hourglass';
  static const thumbsUp = 'thumbs-up';
  static const thumbsDown = 'thumbs-down';
  static const star = 'star';
  static const calendar = 'calendar';
  static const users = 'users';
  static const userPlus = 'user-plus';
  static const user = 'user';
  static const bell = 'bell';
  static const download = 'download';
  static const image = 'image';
  static const message = 'message';
  static const wallet = 'wallet';
  static const split = 'split';
  static const calendarClock = 'calendar-clock';
  static const listChecks = 'list-checks';
  static const route = 'route';
  static const globe = 'globe';
  static const pace = 'pace';
  static const heart = 'heart';
}

/// 장소 종류 → 아이콘 이름(웹 categoryIcon). 모르는 종류는 'cat-other'.
const Map<String, String> kCategoryIcon = {
  'restaurant': 'cat-restaurant',
  'cafe': 'cat-cafe',
  'bar': 'cat-bar',
  'sight': 'cat-sight',
  'shopping': 'cat-shopping',
  'stay': 'cat-stay',
  'other': 'cat-other',
};
