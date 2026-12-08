// 웹 그래픽·문구 함수의 결과를 덤프한다(명세 §6.2-0). 웹·백엔드 파일은 import만 한다(쓰기 없음).
//
//   cd D:/orca/tripin-frontend && node --import "file:///D:/orca/tripin-backend/node_modules/tsx/dist/esm/index.mjs" \
//     D:/orca/tripin-app/tool/web_dump/dump.tsx --out D:/orca/tripin-app
//
// JSX를 쓰지 않고 createElement만 쓴다. 내보내지 않은 웹 함수(상태 프리셋·로그인 문구)는 웹 원문을 읽어
// 이 폴더의 .tmp/에 그 부분만 옮겨 적은 뒤 import한다(웹 파일은 그대로).
import { createElement as h } from 'file:///D:/orca/tripin-frontend/node_modules/react/index.js';
import { renderToStaticMarkup } from 'file:///D:/orca/tripin-frontend/node_modules/react-dom/server.node.js';
import { mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const WEB = 'D:/orca/tripin-frontend/src';
const webUrl = (p: string) => pathToFileURL(join(WEB, p)).href;
const HERE = dirname(fileURLToPath(import.meta.url));

const outArg = process.argv.indexOf('--out');
const OUT = outArg > 0 ? process.argv[outArg + 1]! : 'D:/orca/tripin-app';
const GEN = '// 생성됨: tool/web_dump/dump.tsx — 손으로 고치지 않는다';

const fmt: any = await import(webUrl('lib/format.ts'));
const icons: any = await import(webUrl('ui/icons.tsx'));
const brand: any = await import(webUrl('ui/brand.tsx'));
const pattern: any = await import(webUrl('ui/graphics/pattern.tsx'));
const avatar: any = await import(webUrl('ui/avatar.tsx'));
const cities: any = await import(webUrl('ui/graphics/city/cities.tsx'));
const features: any = await import(webUrl('lib/features.ts'));
const todo: any = await import(webUrl('lib/trip-todo.ts'));
const api: any = await import(webUrl('lib/api.ts'));

const written: string[] = [];
function write(rel: string, text: string) {
  const p = join(OUT, rel);
  mkdirSync(dirname(p), { recursive: true });
  writeFileSync(p, text);
  written.push(rel);
}
const json = (v: unknown) => `${JSON.stringify(v, null, 1)}\n`;

// ---------------------------------------------------------------- 작은 SVG 해석기(정적 마크업 → 나무)

interface XNode {
  tag: string;
  attrs: Record<string, string>;
  children: XNode[];
}

function parseSvg(markup: string): XNode[] {
  const root: XNode = { tag: '#root', attrs: {}, children: [] };
  const stack: XNode[] = [root];
  const re = /<\/?([a-zA-Z][\w:-]*)((?:\s+[\w:-]+="[^"]*")*)\s*(\/?)>/g;
  let m: RegExpExecArray | null;
  while ((m = re.exec(markup))) {
    const [whole, tag, attrText, selfClose] = m;
    if (whole.startsWith('</')) {
      stack.pop();
      continue;
    }
    const attrs: Record<string, string> = {};
    for (const a of attrText!.matchAll(/([\w:-]+)="([^"]*)"/g)) {
      attrs[a[1]!] = a[2]!.replace(/&quot;/g, '"').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');
    }
    const node: XNode = { tag: tag!, attrs, children: [] };
    stack[stack.length - 1]!.children.push(node);
    if (!selfClose) stack.push(node);
  }
  return root.children;
}

const num = (v: string | undefined) => (v === undefined ? undefined : Number(v));

/** 도시 그림 도형: {tag, d | cx,cy,r | x,y,w,h,rx, cls, strokeWidth?, weight?(data-weight)} + g(묶음: tf·cls·clip·children) */
function shapes(nodes: XNode[], clips: Map<string, XNode[]>): any[] {
  const out: any[] = [];
  for (const n of nodes) {
    if (n.tag === 'clipPath') {
      clips.set(n.attrs.id!, n.children);
      continue;
    }
    if (n.tag === 'defs') {
      shapes(n.children, clips);
      continue;
    }
    const base: any = { tag: n.tag };
    if (n.attrs.class) base.cls = n.attrs.class;
    if (n.attrs['stroke-width']) base.strokeWidth = Number(n.attrs['stroke-width']);
    if (n.attrs.opacity) base.opacity = Number(n.attrs.opacity);
    if (n.attrs['data-weight']) base.weight = n.attrs['data-weight'];
    if (n.attrs.transform) base.tf = n.attrs.transform;
    if (n.attrs['fill-rule']) base.fillRule = n.attrs['fill-rule'];
    switch (n.tag) {
      case 'path':
        out.push({ ...base, d: n.attrs.d });
        break;
      case 'circle':
        out.push({ ...base, cx: num(n.attrs.cx) ?? 0, cy: num(n.attrs.cy) ?? 0, r: num(n.attrs.r) });
        break;
      case 'ellipse':
        out.push({ ...base, cx: num(n.attrs.cx) ?? 0, cy: num(n.attrs.cy) ?? 0, rx: num(n.attrs.rx), ry: num(n.attrs.ry) });
        break;
      case 'rect':
        out.push({
          ...base,
          x: num(n.attrs.x) ?? 0,
          y: num(n.attrs.y) ?? 0,
          w: num(n.attrs.width),
          h: num(n.attrs.height),
          ...(n.attrs.rx ? { rx: num(n.attrs.rx) } : {}),
        });
        break;
      case 'g': {
        const kids = shapes(n.children, clips);
        const cp = n.attrs['clip-path'];
        const g: any = { ...base, children: kids };
        if (cp) {
          const id = /url\(#([^)]+)\)/.exec(cp)?.[1];
          if (id && clips.has(id)) g.clip = shapes(clips.get(id)!, clips);
        }
        out.push(g);
        break;
      }
      default:
        out.push({ ...base, unsupported: true });
    }
  }
  return out;
}

const svgOf = (...kids: any[]) => renderToStaticMarkup(h('svg', null, ...kids));
const shapesOf = (...kids: any[]) => {
  const clips = new Map<string, XNode[]>();
  const tree = parseSvg(svgOf(...kids));
  return shapes(tree[0]?.children ?? [], clips);
};

// ---------------------------------------------------------------- Dart 상수 글자

function dartStr(s: string): string {
  return `'${s.replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/\$/g, '\\$').replace(/\n/g, '\\n')}'`;
}

function dartLit(v: unknown, ind = ''): string {
  if (v === null || v === undefined) return 'null';
  if (typeof v === 'string') return dartStr(v);
  if (typeof v === 'number') return Number.isInteger(v) ? String(v) : String(v);
  if (typeof v === 'boolean') return String(v);
  const next = `${ind}  `;
  if (Array.isArray(v)) {
    if (v.length === 0) return '[]';
    return `[\n${v.map((x) => `${next}${dartLit(x, next)},`).join('\n')}\n${ind}]`;
  }
  const entries = Object.entries(v as Record<string, unknown>).filter(([, x]) => x !== undefined);
  if (entries.length === 0) return '{}';
  return `{\n${entries.map(([k, x]) => `${next}${dartStr(k)}: ${dartLit(x, next)},`).join('\n')}\n${ind}}`;
}

const camel = (s: string) => s.replace(/-([a-z0-9])/g, (_, c: string) => c.toUpperCase());

// ---------------------------------------------------------------- 1. 아이콘

function toPath(tag: string, a: Record<string, string>): string {
  const n = (k: string) => Number(a[k] ?? 0);
  switch (tag) {
    case 'path':
      return a.d!;
    case 'circle': {
      const cx = n('cx');
      const cy = n('cy');
      const r = n('r');
      return `M${cx - r} ${cy}a${r} ${r} 0 1 0 ${2 * r} 0a${r} ${r} 0 1 0 ${-2 * r} 0Z`;
    }
    case 'ellipse': {
      const cx = n('cx');
      const cy = n('cy');
      const rx = n('rx');
      const ry = n('ry');
      return `M${cx - rx} ${cy}a${rx} ${ry} 0 1 0 ${2 * rx} 0a${rx} ${ry} 0 1 0 ${-2 * rx} 0Z`;
    }
    case 'rect': {
      const x = n('x');
      const y = n('y');
      const w = n('width');
      const hh = n('height');
      const rx = Math.min(Number(a.rx ?? a.ry ?? 0), w / 2, hh / 2);
      if (!rx) return `M${x} ${y}h${w}v${hh}h${-w}Z`;
      return (
        `M${x + rx} ${y}h${w - 2 * rx}a${rx} ${rx} 0 0 1 ${rx} ${rx}v${hh - 2 * rx}a${rx} ${rx} 0 0 1 ${-rx} ${rx}` +
        `h${-(w - 2 * rx)}a${rx} ${rx} 0 0 1 ${-rx} ${-rx}v${-(hh - 2 * rx)}a${rx} ${rx} 0 0 1 ${rx} ${-rx}Z`
      );
    }
    case 'line':
      return `M${n('x1')} ${n('y1')}L${n('x2')} ${n('y2')}`;
    case 'polyline':
    case 'polygon': {
      const pts = (a.points ?? '').trim().split(/[\s,]+/).map(Number);
      let d = '';
      for (let i = 0; i + 1 < pts.length; i += 2) d += `${i === 0 ? 'M' : 'L'}${pts[i]} ${pts[i + 1]}`;
      return tag === 'polygon' ? `${d}Z` : d;
    }
    default:
      throw new Error(`아이콘 도형 ${tag}`);
  }
}

{
  const names: string[] = icons.ICON_NAMES;
  const entries: string[] = [];
  const consts: string[] = [];
  const reserved = new Set(['new', 'switch', 'default', 'class', 'in', 'is', 'do', 'if', 'for', 'var', 'void', 'with', 'external']);
  for (const name of names) {
    const tree = parseSvg(icons.iconInner(name));
    const pieces = tree.map((node) => {
      const fill = node.attrs.fill && node.attrs.fill !== 'none';
      return `IconPiece(${dartStr(toPath(node.tag, node.attrs))}${fill ? ', fill: true' : ''})`;
    });
    entries.push(`  ${dartStr(name)}: [\n${pieces.map((p) => `    ${p},`).join('\n')}\n  ],`);
    let id = camel(name);
    if (reserved.has(id)) id = `${id}Icon`;
    consts.push(`  static const ${id} = ${dartStr(name)};`);
  }
  const cats = ['restaurant', 'cafe', 'bar', 'sight', 'shopping', 'stay', 'other'];
  const iconsSrc = readFileSync(join(WEB, 'ui/icons.tsx'), 'utf8');
  const license = /ISC License[\s\S]*?THIS SOFTWARE\./.exec(iconsSrc)?.[0] ?? '';
  write(
    'lib/ui/icons/icon_data.g.dart',
    `${GEN}
// 출처: tripin-frontend src/ui/icons.tsx(ICON_DATA). circle·rect·line·polyline·polygon은 path로 바꿨다.
// 모양은 Lucide(https://lucide.dev)의 같은 이름 아이콘. 브랜드·여행 고유 아이콘(도리이 cat-sight)만 직접 그림.
//
${license
  .split('\n')
  .map((l) => `// ${l.replace(/^\s*\*\s?/, '')}`)
  .join('\n')}

/// 아이콘 한 조각: SVG path(24 격자)와 채움 여부.
class IconPiece {
  const IconPiece(this.d, {this.fill = false});
  final String d;
  final bool fill;
}

/// 아이콘 이름 → 조각들(웹 ICON_DATA 순서 그대로).
const Map<String, List<IconPiece>> kIconData = {
${entries.join('\n')}
};

/// 아이콘 이름 상수(웹 IconName).
abstract final class TI {
${consts.join('\n')}
}

/// 장소 종류 → 아이콘 이름(웹 categoryIcon). 모르는 종류는 'cat-other'.
const Map<String, String> kCategoryIcon = {
${cats.map((c) => `  ${dartStr(c)}: ${dartStr(icons.categoryIcon(c))},`).join('\n')}
};
`,
  );
}

// ---------------------------------------------------------------- 2. 로고

{
  const full: string = brand.LOGO_PATH;
  const sil: string = brand.LOGO_SILHOUETTE;
  const play = full.slice(sil.length).trim();
  write(
    'lib/ui/brand/brand_data.g.dart',
    `${GEN}
// 출처: tripin-frontend src/ui/brand.tsx

/// 로고 viewBox(24×24).
const double kLogoViewBox = 24;

/// 로고 마크 전체(evenodd: 둥근 사각 머리 + 핀 꼬리 + 뚫린 재생 삼각형).
const String kLogoPath = ${dartStr(full)};

/// 로고 실루엣(재생 구멍 없음). 지도 종류 핀의 몸통.
const String kLogoSilhouette = ${dartStr(sil)};

/// 재생 삼각형만.
const String kLogoPlay = ${dartStr(play)};
`,
  );
}

// ---------------------------------------------------------------- 3. 도시 그림(CityArt와 같은 순서·같은 변환)

{
  const f1 = (n: number) => Math.round(n * 10) / 10;
  const variants = ['band', 'wide', 'strip', 'square', 'badge'] as const;
  const keys = Object.keys(cities.CITIES);
  const data: Record<string, any> = {};
  for (const key of keys) {
    const def = cities.CITIES[key];
    const byVariant: Record<string, any> = {};
    for (const variant of variants) {
      const f = cities.FRAMES[variant];
      const k = f.s * (def.k ?? 1);
      const sunR = f.h * def.sun.r * (variant === 'badge' ? 1.4 : 1);
      const sx = variant === 'badge' ? f.w * 0.24 : f.w * def.sun.x;
      const sy = variant === 'badge' ? f.h * 0.26 : f.h * def.sun.y;
      const id = `city-${key}-${variant}`;
      byVariant[variant] = {
        frame: { w: f.w, h: f.h, gy: f.gy, cx: f.cx, s: f.s },
        sun: { cx: f1(sx), cy: f1(sy), r: f1(sunR), haloR: f1(sunR * 1.55) },
        clouds:
          variant === 'badge'
            ? []
            : cities.CLOUDS[variant].map(([x, y, s]: number[]) => ({ tx: f1(f.w * x), ty: f1(f.h * y), scale: s })),
        far: shapesOf(def.far(f)),
        mark: {
          tx: f1(f.cx + (def.dx ?? 0) * k),
          ty: f.gy,
          scale: f1(k * 1000) / 1000,
          shapes: shapesOf(def.mark(id)),
        },
        groundRect: { y: f.gy, w: f.w, h: f.h - f.gy },
        horizon: { y: f.gy, w: f.w, h: Math.max(1, f1(2 * f.s)) },
        near: def.near ? shapesOf(def.near(f)) : [],
        snow:
          def.ground === 'snowy' && variant !== 'badge'
            ? cities.SNOW.map(([x, y]: number[]) => ({ cx: f1(f.w * x), cy: f1(f.gy * y), r: f1(Math.max(1.2, 2.2 * f.s)) }))
            : [],
      };
    }
    data[key] = { label: def.label, sky: def.sky, ground: def.ground, variants: byVariant };
  }
  const cloudShapes = shapesOf(cities.cloud(0, 0, 1, 0))[0]?.children ?? [];
  write(
    'lib/ui/graphics/city/city_art_data.g.dart',
    `${GEN}
// 출처: tripin-frontend src/ui/graphics/city/cities.tsx(CITIES·FRAMES·CLOUDS·cloud·SNOW)를
// city-art.tsx CityArt와 같은 순서·같은 변환으로 조립했다.
// 도시 키 → {label, sky(하늘 계열), ground(바닥 종류), variants: {band|wide|strip|square|badge →
//   frame{w,h,gy,cx,s}, sun{cx,cy,r,haloR}, clouds[{tx,ty,scale}], far[], mark{tx,ty,scale,shapes[]}, groundRect, horizon, near[], snow[]}}.
// 도형 = {tag: path|circle|rect|ellipse|g, d | cx,cy,r | x,y,w,h,rx, cls, strokeWidth?, tf?(SVG transform), clip?(g만), children?(g만)}.

/// 구름 하나의 도형(구름 자리 clouds[i]의 translate(tx ty) scale(scale) 안에 그림).
const List<Map<String, Object?>> kCloudShapes = ${dartLit(cloudShapes)};

const Map<String, Map<String, Object?>> kCityArtData = ${dartLit(data)};
`,
  );
}

// ---------------------------------------------------------------- 4. 무늬·바코드·seeded·아바타

{
  const kinds = ['contour', 'dots', 'grid', 'rings'];
  const vectors: any[] = [];
  for (const kind of kinds) {
    for (let seed = 1; seed <= 12; seed++) {
      const markup = renderToStaticMarkup(h(pattern.Pattern, { kind, seed, w: 90, h: 160 }));
      const tree = parseSvg(markup)[0]!;
      vectors.push({
        kind,
        seed,
        w: 90,
        h: 160,
        elements: tree.children.map((n) => ({ tag: n.tag, ...n.attrs })),
      });
    }
  }
  write('test/fixtures/web/pattern_vectors.json', json({ patternFor: Array.from({ length: 12 }, (_, i) => pattern.patternFor(i + 1)), vectors }));

  const words = [
    '도쿄 먹방 3박 4일', '도쿄', 'osaka', '', 'a', '교토 벚꽃', '후쿠오카 1박', 'TYO', 'ICN', '여행',
    '오키나와 바다 여행 일주일', '😀 이모지', '삿포로 눈축제', 'Nagoya castle', '요코하마', '12345', '  공백  ', '後', 'x'.repeat(40), '지우와 친구들',
  ];
  const barcode = words.map((s) => {
    const seed = pattern.hashSeed(s);
    const markup = renderToStaticMarkup(h(pattern.Barcode, { seed }));
    const tree = parseSvg(markup)[0]!;
    return { text: s, seed, bars: tree.children.map((n) => ({ d: n.attrs.d, w: Number(n.attrs['stroke-width']) })) };
  });
  const seeds = [1, 2, 7, 42, 2 ** 31, 4_000_000_000, 0, 123456789, 2 ** 32 + 5, 9.7];
  const seq = seeds.map((s) => {
    const r = pattern.seeded(s);
    return { seed: s, values: Array.from({ length: 8 }, () => r()) };
  });
  write('test/fixtures/web/barcode_vectors.json', json({ barcode, seeded: seq }));

  const names = [
    '지우', '민준', '서연', '하준', '도윤', '서준', '예준', '시우', '주원', '하은',
    'jiwoo', 'Minjun', 'seo yeon', ' 지우 ', '  ', '', '😀', '👨‍👩‍👧', '🇰🇷 한국', 'é',
    '김', '이', '박', '최', '정', '강', '조', '윤', '장', '임',
    '여행 가는 곰', 'trip.lover', '@jiwoo.trip', '1234', 'A', 'z', '가나다라마바사아자차카', 'éclair', '東京', 'ㄱ',
  ];
  write(
    'test/fixtures/web/avatar_vectors.json',
    json(names.map((name) => ({ name, color: avatar.avatarColor(name), letter: fmt.firstGrapheme(name.trim()) || '?' }))),
  );
}

// ---------------------------------------------------------------- 5. 형식 도우미 벡터(§4.12)

{
  // now = 2026-12-08T12:00:00+09:00
  const NOW = Date.UTC(2026, 11, 8, 3, 0, 0);
  const now = new Date(NOW);
  const saves = JSON.parse(readFileSync(join(OUT, 'test/fixtures/api/saves.json'), 'utf8')).saves as any[];
  const base = saves[0];
  const place = (o: Record<string, unknown>) => ({ ...base.place, ...o });
  const save = (o: Record<string, unknown>) => ({ ...base, ...o });
  const cases: any[] = [];
  const add = (fn: string, args: unknown[], out: unknown) => cases.push({ fn, args, out });

  for (const s of ['지우', '  민준', 'jiwoo', '', '   ', '👨‍👩‍👧 가족', '🇰🇷한국', 'e\u0301clair', '각', '\u1100\u1161\u11a8', '😀😀', '東京']) {
    add('firstGrapheme', [s], fmt.firstGrapheme(s));
  }
  const dates: [string | null, any][] = [
    ['2027-01-15', {}], ['2027-01-15', { weekday: false }], ['2027-01-15', { short: true }], ['2027-01-15', { short: true, weekday: false }],
    [null, {}], ['bad', {}], ['2026-02-31', {}], ['2027-12-31', {}], ['2027-01-15T10:00:00Z', {}], ['2026-12-08', { weekday: true }],
  ];
  for (const [iso, o] of dates) add('fmtDate', [iso, o], fmt.fmtDate(iso, o));
  const pairs: [string | null, string | null][] = [
    ['2027-01-15', '2027-01-18'], ['2027-01-15', '2027-01-15'], ['2027-01-18', '2027-01-15'], [null, '2027-01-15'],
    ['2027-01-15', null], ['2026-12-31', '2027-01-02'], ['2027-02-27', '2027-03-02'],
  ];
  for (const [s, e] of pairs) add('nightsDays', [s, e], fmt.nightsDays(s, e));
  for (const [s, e] of pairs) add('dateRange', [s, e, {}], fmt.dateRange(s, e));
  for (const [s, e] of pairs.slice(0, 3)) add('dateRange', [s, e, { weekday: true }], fmt.dateRange(s, e, { weekday: true }));
  const ddays: [string | null, string | null][] = [
    ['2027-01-15', '2027-01-18'], ['2026-12-09', '2026-12-10'], ['2026-12-08', '2026-12-10'], ['2026-12-05', '2026-12-08'],
    ['2026-12-01', '2026-12-07'], ['2026-12-08', null], ['2026-12-07', null], [null, null], ['bad', '2027-01-01'],
  ];
  for (const [s, e] of ddays) add('dday', [s, e, NOW], fmt.dday(s, e, now));
  const agos = [
    NOW - 30_000, NOW + 5_000, NOW - 60_000, NOW - 5 * 60_000, NOW - 59 * 60_000, NOW - 2 * 3_600_000,
    NOW - 23 * 3_600_000, NOW - 24 * 3_600_000, NOW - 7 * 86_400_000, NOW - 8 * 86_400_000,
    NOW - 200 * 86_400_000, Date.UTC(2025, 0, 15, 3, 0, 0), Date.UTC(2026, 0, 1, 3, 0, 0),
  ];
  for (const t of agos) add('ago', [t, NOW], fmt.ago(t, now));
  for (const c of ['도쿄', ' 오사카 ', '서울', '', '나고야', '요코하마']) add('cityHanja', [c], fmt.cityHanja(c));
  for (const c of ['restaurant', 'cafe', 'bar', 'sight', 'shopping', 'stay', 'other']) add('catLabel', [c], fmt.CAT_LABEL[c]);
  const places = [
    place({}),
    place({ cuisine: null }),
    place({ cuisine: '  ', category: 'cafe', area: null }),
    place({ cuisine: null, category: 'other', area: null, city: null }),
    place({ cuisine: null, category: 'zoo' }),
    place({ cuisine: null, category: 'stay', area: '  ', city: '오사카' }),
  ];
  for (const p of places) add('placeMeta', [p], fmt.placeMeta(p));
  add('placeMeta', [null], fmt.placeMeta(null));
  const subs = [
    save({}),
    save({ subtitle: '牛かつもと村 渋谷店' }),
    save({ place: place({ nameLocal: base.title }) }),
    save({ place: place({ nameLocal: null }) }),
  ];
  for (const s of subs) add('placeSubline', [s], fmt.placeSubline(s));
  for (const s of subs) add('cardMeta', [s], fmt.cardMeta(s));
  add('placeCount', [saves], fmt.placeCount(saves));
  add('placeCount', [[]], fmt.placeCount([]));
  for (const p of ['relaxed', 'packed', 'normal', null, 'weird']) add('paceInfo', [p], fmt.paceInfo(p));
  const josaWords = ['지우', '민준', '서울', '도쿄', '@jiwoo.trip', 'Tripin', 'apple', 'mail', '1', '2', '3', '7', '10', '꽃', '물', '바다', 'pizza', 'book', '', '  밥  ', '東京', 'L'];
  const josaPairs = ['을/를', '이/가', '은/는', '으로/로', '과/와'];
  let ji = 0;
  for (const w of josaWords) {
    for (const p of josaPairs) {
      if ((ji++ % 3) !== 0 && w !== '서울' && w !== '물') continue;
      add('josa', [w, p], fmt.josa(w, p));
    }
  }
  const clips: [string, number, string][] = [
    ['도쿄 시부야 규카츠 모토무라 웨이팅 30분 오픈런 추천', 20, '을/를'],
    ['짧은 이름', 20, '을/를'],
    ['정확히스무자인이름입니다정확히스무자요', 20, '이/가'],
    ['  공백 있는 이름  ', 4, '은/는'],
    ['😀😀😀 이모지 이름', 2, '으로/로'],
  ];
  for (const [t, n, p] of clips) add('clipName', [t, n, p], fmt.clipName(t, n, p));
  for (const u of ['jiwoo.trip', '@@x', '', null, '  ', ' @a ']) add('igName', [u], fmt.igName(u));
  for (const [n, m] of [['지우', false], ['', false], [null, false], ['지우', true], ['지우', null], ['  민준 ', false]] as const) {
    add('adderText', [n, m], fmt.adderText(n, m));
  }
  for (const n of ['지우', null, '  ']) add('fixerText', [n], fmt.fixerText(n));
  for (const a of ['tripin.app', '@tripin.app', null, '  ']) add('accountName', [a], fmt.accountName(a));
  for (const a of ['tripin.app', '@tripin.app', null, '  ']) add('accountTo', [a], fmt.accountTo(a));
  for (const o of ['지우', null, ' ']) add('ownerLine', [o], fmt.ownerLine(o));
  for (const [n, m] of [['지우', true], ['민준', false], [null, false], ['  ', false]] as const) add('doneByText', [n, m], fmt.doneByText(n, m));
  for (const c of ['도쿄', '도쿄 시부야', '도쿄도', null, '서울', ' 오키나와 ', '교토']) {
    add('cityCode', [c], fmt.cityCode(c));
    add('cityKey', [c], fmt.cityKey(c));
  }
  const caps: [string | null, string][] = [
    [base.caption, base.title],
    ['#도쿄맛집 #시부야', '제목 😀'],
    ['🥩🍣\n두 번째 줄 📍가게', '타이틀'],
    [null, '그냥 제목 🎉'],
    ['\n\n  둘째 줄부터 시작  \n셋째', 't'],
    ['🇯🇵 국기와 👍🏻 피부색 1️⃣ 키캡', 't'],
    ['📍가게 이름만', '가게 제목'],
    ['', ''],
  ];
  for (const [c, t] of caps) add('reelCaption', [c, t], fmt.reelCaption({ caption: c, title: t }));
  for (const s of [30, 0, null, 59.6, 61, 3600, -1, 0.4, 0.5, 125.5]) add('reelDuration', [s], fmt.reelDuration(s));
  const rp = [
    save({}),
    save({ place: place({ name: '  ' }) }),
    save({ place: place({ name: null, nameLocal: null }), placeConfirmed: '확정 이름' }),
    save({ place: place({ name: null, nameLocal: null }), placeConfirmed: null }),
  ];
  for (const s of rp) add('reelPlaceName', [s], fmt.reelPlaceName(s));
  write(
    'test/fixtures/web/format_vectors.json',
    json({ now: NOW, consts: { HOME_CODE: fmt.HOME_CODE, HOME_CITY: fmt.HOME_CITY, FALLBACK_CODE: fmt.FALLBACK_CODE }, cases }),
  );
}

// ---------------------------------------------------------------- 6. 문구(상태 프리셋·SOON·로그인)

async function importExtract(name: string, src: string, prelude: string, from: RegExp, to: RegExp, exportsLine: string) {
  const start = src.search(from);
  if (start < 0) throw new Error(`${name}: 시작을 못 찾음`);
  const rest = src.slice(start);
  const endM = to.exec(rest);
  if (!endM) throw new Error(`${name}: 끝을 못 찾음`);
  const body = rest.slice(0, endM.index + endM[0].length);
  const dir = join(HERE, '.tmp');
  mkdirSync(dir, { recursive: true });
  const file = join(dir, `${name}.ts`);
  writeFileSync(file, `${prelude}\n${body}\n${exportsLine}\n`);
  return import(pathToFileURL(file).href);
}

{
  const statusSrc = readFileSync(join(WEB, 'ui/status.tsx'), 'utf8');
  const st: any = await importExtract(
    'status_preset',
    statusSrc,
    'type IconName = string; type Tone = string; type EmptySceneKind = string; type StatusKind = string;',
    /interface Preset \{/,
    /\nfunction preset\([\s\S]*?\n\}\n/,
    'export { preset, LINK_SUB, LINK_NOTE };',
  );
  const kinds = ['offline', 'server', 'tripNotFound', 'unknownRoute', 'linkExpired', 'linkInvalid', 'linkUsed', 'inviteInvalid', 'codeExpired'];
  const presets: any = {};
  for (const k of kinds) presets[k] = { loggedIn: st.preset(k, true), loggedOut: st.preset(k, false) };

  const loginSrc = readFileSync(join(WEB, 'features/auth/login-sheet.tsx'), 'utf8');
  const lg: any = await importExtract(
    'login_copy',
    loginSrc,
    '',
    /export type LoginReason/,
    /const NICK_ERROR = [^\n]*\n/,
    'export { LOGIN_TITLE, NO_SOCIAL_TITLE, NO_SOCIAL_SUB, newAccountHelp, NICK_ERROR };',
  );
  const reasons = ['start', 'connect', 'link', 'join', 'create', 'view', 'view-trip', 'expired'];
  const login: any = {};
  for (const r of reasons) {
    login[r] = {
      title: lg.loginTitle(r, false),
      titleNoSocial: lg.loginTitle(r, true),
      sub: lg.loginSub(r, false),
      subNoSocial: lg.loginSub(r, true),
      newAccountHelp: lg.newAccountHelp(r, false),
      newAccountHelpNoSocial: lg.newAccountHelp(r, true),
    };
  }
  write(
    'test/fixtures/web/copy.json',
    json({
      status: presets,
      errorInline: { offline: '인터넷 연결이 끊겼어요', fallback: '잠시 문제가 생겼어요', retry: '다시 시도' },
      soon: features.SOON,
      soonTag: features.SOON_TAG,
      tripMenuSoon: { owner: features.tripMenuSoon(true), member: features.tripMenuSoon(false), unknown: features.tripMenuSoon(undefined) },
      login,
      loginConsts: {
        LOGIN_SUB: lg.LOGIN_SUB,
        NEW_ACCOUNT_NOTE: lg.NEW_ACCOUNT_NOTE,
        NICK_LABEL: lg.NICK_LABEL,
        NICK_PLACEHOLDER: lg.NICK_PLACEHOLDER,
        NICK_MAX: lg.NICK_MAX,
        NICK_ERROR: lg.NICK_ERROR,
      },
      todo: { labels: todo.TODO_LABEL, tabs: todo.TODO_TAB, doneText: todo.TODO_DONE_TEXT },
      api: { OFFLINE_TEXT: api.OFFLINE_TEXT, SERVER_TEXT: api.SERVER_TEXT },
    }),
  );
  rmSync(join(HERE, '.tmp'), { recursive: true, force: true });
}

// ---------------------------------------------------------------- 7. 장면 끝 모습(참고용 SVG)

{
  const skipped: string[] = [];
  const tryScene = async (file: string, mod: string, make: (m: any) => any) => {
    try {
      const m: any = await import(webUrl(mod));
      write(`test/fixtures/web/scenes/${file}.svg`, `${renderToStaticMarkup(make(m))}\n`);
    } catch (e) {
      skipped.push(`${file}: ${(e as Error).message.split('\n')[0]}`);
    }
  };
  const kinds = ['places', 'trips', 'plan', 'check', 'not-found', 'offline', 'server', 'link-expired', 'link-invalid', 'link-used', 'locked'];
  for (const k of kinds) await tryScene(`empty-${k}`, 'ui/graphics/scenes/empty-scene.tsx', (m) => h(m.EmptyScene, { kind: k, play: false }));
  await tryScene('onboarding', 'ui/graphics/scenes/onboarding-scene.tsx', (m) => h(m.OnboardingScene, { play: false }));
  await tryScene('done', 'ui/graphics/scenes/done-scene.tsx', (m) => h(m.DoneScene, { play: false }));
  await tryScene('howto', 'features/howto-sheet.tsx', (m) => h(m.HowtoScene, { play: false }));
  write('test/fixtures/web/scenes/SKIPPED.txt', skipped.length ? `${skipped.join('\n')}\n` : '(없음)\n');
}

console.log(`덤프함(${written.length}):\n${written.join('\n')}`);
