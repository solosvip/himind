// 视频那面墙怎么排：一条提示词一条胶片，长短就是秒数，一格 16:9 正好五秒；一行三十秒，窄的时候十五秒、十秒，再长的折成几行。
// 都是照尺寸算出来的数，不量页面：一行放哪几条、一条折成几行、每一截摆在哪、鼠标那儿是第几秒，照的是同一份。
// 没有画面的（没有视频、视频还没下到电脑上）：封面后面接着各段的字，每段多宽看字有多少。
// 连封面都没有的，长短摆不出什么来：不照秒数，排成整齐的几栏，一栏一条，段多、字多的多占一栏（一篇文章里给一百条的，多半是这样）。
import type { Prompt } from '../../bridge';
import type { Film } from './filmClip';
import type { Cut } from './filmCuts';
import { alignRows } from './seams';
import type { WallRow } from './wallPlan';

/** 没有画面的，照各段的字分宽窄 */
type Worded = Pick<Prompt, 'text' | 'segments'>;

/** 一行里两条之间；一条里剪开的两截之间、折成的两行之间；胶片下面名字那一行 */
export interface FilmSpace {
  gutter: number;
  cut: number;
  foot: number;
}

/** 一行多少秒；一秒多宽（连后面那条缝）；胶片多高 */
export interface FilmScale {
  row: number;
  second: number;
  high: number;
}

/** 一条里挨着摆的一块 */
export interface FilmPart {
  look: 'film' | 'cover' | 'words';
  from: number;
  to: number;
  /** 写着它的是第几段字 */
  beat: number | null;
  /** 从这一行的左边算 */
  x: number;
  w: number;
}

export interface FilmLine {
  w: number;
  parts: FilmPart[];
}

/** 只多出这么一点的不为它折行；最多折成几行，再长的压紧 */
const SPARE = 0.8, MOST_LINES = 3;
/** 一行差一点满的撑满；太空的不硬撑 */
const STRETCH = 1.28, SQUEEZE = 1.08;
/** 剩的地方放得下后面的就提上来，只往后看这么多条 */
const AHEAD = 8;
/** 没有画面的：一段字最窄多少，左右一共留多少，最多几行；一行字多高，上面留多少 */
const NARROWEST = 110, INSET = 26, BARE_LINES = 2, LINE = 17, TOP = 14;
/** 连封面都没有的：一栏最窄多少；一段字想要多宽；差一点放不下的不多占一栏；不分段的字再多也只占两栏（点开看全） */
const COLUMN = 340, ROOMY = 180, OVER = 1.25, PLAIN_MOST = 2;

export function scaleOf(width: number, { gutter }: FilmSpace): FilmScale {
  const row = width >= 1400 ? 30 : width >= 640 ? 15 : 10, second = (width + gutter) / row;
  return { row, second, high: Math.round((second * 5 * 9) / 16) };
}

/** 一组怎么分成一排排：照先后往下排，剩的地方后面有正好放得下的就提上来 */
export function filmRows(some: readonly { film: Film; prompt: Worded | null }[], width: number, space: FilmSpace): WallRow[] {
  const { row, second } = scaleOf(width, space), left = some.map((_, index) => index), rows: WallRow[] = [];
  const lays = some.map(({ film, prompt }) => layOf(film, prompt, width, space)), lay = (index: number) => lays[index]!;
  while (left.length) {
    const order = [left.shift()!];
    let sum = lay(order[0]!);
    for (let at = 0; at < Math.min(left.length, AHEAD); ) {
      if (sum + lay(left[at]!) > row * SQUEEZE) at += 1;
      else {
        sum += lay(left[at]!);
        order.push(left.splice(at, 1)[0]!);
      }
    }
    const each = row / sum < STRETCH ? (width + space.gutter) / sum : second;
    let at = 0;
    const boxes = order.map((index) => {
      const x = Math.round(at * each), { film, prompt } = some[index]!;
      at += lay(index);
      const w = Math.round(at * each - space.gutter) - x;
      return { x, y: 0, w, h: filmHeight(linesOf(film, prompt, w, width, space).length, width, space) };
    });
    rows.push({ height: Math.max(...boxes.map((one) => one.h)), boxes, order });
  }
  return alignRows(rows, space.gutter);
}

/** 摆多少秒宽：有画面、有封面的照它多长；连封面都没有的占一栏，或者几栏 */
function layOf({ clips, lay }: Film, prompt: Worded | null, width: number, space: FilmSpace): number {
  if (clips.length || !prompt) return lay;
  const { row, high } = scaleOf(width, space), columns = Math.max(1, Math.floor((width + space.gutter) / (COLUMN + space.gutter)));
  const one = (width + space.gutter) / columns - space.gutter, want = needsOf(prompt, high, ROOMY).reduce((sum, each) => sum + each, 0);
  return (row / columns) * Math.min(columns, Math.ceil(want / (one * OVER)), prompt.segments.length ? columns : PLAIN_MOST);
}

export function filmHeight(lines: number, width: number, space: FilmSpace): number {
  return lines * scaleOf(width, space).high + (lines - 1) * space.cut + space.foot;
}

/** 一条折成几行，每一行里各摆什么。own：它自己多宽；width：整面墙多宽 */
export function linesOf(film: Film, prompt: Worded | null, own: number, width: number, space: FilmSpace): FilmLine[] {
  if (!film.strip) return prompt ? bareLines(film, prompt, own, own < width ? 1 : BARE_LINES, scaleOf(width, space).high, space.cut) : [{ w: own, parts: [] }];
  const { row, second } = scaleOf(width, space), { cuts } = film.clips[film.main]!, long = cuts.at(-1)!.to;
  const count = Math.min(MOST_LINES, Math.max(1, Math.ceil((long - SPARE) / row)));
  if (count === 1) return [oneLine(cuts, own, space.cut)];
  const full = (long / count) * STRETCH >= row;
  return folded(cuts, long, count, row).map((some) => {
    const natural = Math.round((some.at(-1)!.to - some[0]!.from) * second - space.gutter);
    return oneLine(some, full ? width : natural, space.cut);
  });
}

/** 折成 count 行：每行差不多长，断在最靠近平分点的分段处；那附近没有分段处，就断在平分点上，跨着的那一段两行都有 */
function folded(cuts: readonly Cut[], long: number, count: number, row: number): Cut[][] {
  const lines: Cut[][] = [], near = Math.max(row, long / count) / 4;
  let left = [...cuts];
  for (let n = 1; n < count; n++) {
    const want = (long * n) / count, off = (at: number) => Math.abs(at - want);
    const edge = left.reduce((best, one) => (off(one.to) < off(best) ? one.to : best), left[0]!.to), to = off(edge) <= near ? edge : want;
    lines.push(left.filter((one) => one.from < to - 0.01).map((one) => (one.to <= to + 0.01 ? one : { ...one, to })));
    left = left.filter((one) => one.to > to + 0.01).map((one) => (one.from >= to - 0.01 ? one : { ...one, from: to }));
  }
  return [...lines, left];
}

/** 几截照秒数分一行，边都落在整数上；剪得很碎的，缝也跟着小 */
export function oneLine(cuts: readonly Cut[], w: number, most: number): FilmLine {
  const gap = Math.min(most, Math.floor(w / cuts.length / 4)), start = cuts[0]!.from, long = cuts.at(-1)!.to - start, room = w - gap * (cuts.length - 1);
  const edge = (seconds: number) => Math.round((room * (seconds - start)) / long);
  return { w, parts: cuts.map((one, k) => ({ ...one, look: 'film', x: edge(one.from) + gap * k, w: edge(one.to) - edge(one.from) })) };
}

const units = new WeakMap<Worded, readonly number[]>();
/** 每段字有多少，照中文一个字算一个；没分段的是整份 */
function unitsOf(prompt: Worded): readonly number[] {
  const known = units.get(prompt);
  if (known) return known;
  const { text, segments } = prompt, words = segments.length ? segments.map(({ at, length }) => text.slice(at, at + length)) : [text];
  const counted = words.map((one) => {
    const wide = one.match(/[\u2e80-\uffef]/g)?.length ?? 0;
    return wide + (one.length - wide) * 0.53;
  });
  units.set(prompt, counted);
  return counted;
}

/** 每段字在 high 这么高的一行里要多宽，最窄 least */
function needsOf(prompt: Worded, high: number, least: number): number[] {
  const deep = Math.max(1, Math.floor((high - TOP) / LINE));
  return unitsOf(prompt).map((one) => Math.max(least, (one * 12) / (deep * 0.84) + INSET));
}

function bareLines(film: Film, prompt: Worded, own: number, most: number, high: number, gap: number): FilmLine[] {
  const { segments } = prompt, cover = film.clips[film.main]?.cover;
  // 封面照它自己的比例，再宽也给字留一半
  const wide = cover ? Math.round(Math.min(own / 2, high * Math.min(16 / 9, cover.width / cover.height))) : 0;
  const need = needsOf(prompt, high, NARROWEST), sum = need.reduce((all, one) => all + one, wide);
  const count = Math.min(most, need.length, Math.max(1, Math.ceil(sum / own - 0.15))), lines: number[][] = [[]];
  let at = wide;
  need.forEach((one, index) => {
    if (lines.length < count && lines.at(-1)!.length && at + one / 2 > (sum / count) * lines.length) lines.push([]);
    lines.at(-1)!.push(index);
    at += one;
  });
  return lines.map((some, line) => {
    const left = line || !wide ? 0 : wide + gap, k = (own - left - gap * (some.length - 1)) / some.reduce((all, index) => all + need[index]!, 0);
    const front: FilmPart[] = left ? [{ look: 'cover', from: 0, to: film.lay, beat: null, x: 0, w: wide }] : [];
    let x = 0;
    return {
      w: own,
      parts: [...front, ...some.map((index, n): FilmPart => {
        const segment = segments[index], from = Math.round(x * k);
        x += need[index]!;
        return {
          look: 'words', from: segment?.start ?? 0, to: segment?.end ?? film.lay, beat: segment ? index : null,
          x: left + from + gap * n, w: Math.round(x * k) - from,
        };
      })],
    };
  });
}

type Frame = { at: number; src: string };

/** 这一截摆哪几格画面：摆得下几张，就从它自己的那几格里匀着挑；一格都没有的用离它最近的 */
export function shotsFor({ from, to, w }: Pick<FilmPart, 'from' | 'to' | 'w'>, frames: readonly Frame[], each: number): string[] {
  const own = frames.filter((one) => one.at >= from && one.at < to), count = Math.min(own.length, Math.max(1, Math.round(w / each)));
  if (!own.length) {
    const near = frameAt((from + to) / 2, frames);
    return near ? [near] : [];
  }
  return Array.from({ length: count }, (_, k) => own[Math.floor(((k + 0.5) * own.length) / count)]!.src);
}

/** 离这一刻最近的那一格 */
export function frameAt(seconds: number, frames: readonly Frame[]): string | null {
  const off = (one: Frame) => Math.abs(one.at - seconds);
  return frames.reduce<Frame | null>((best, one) => (best && off(best) <= off(one) ? best : one), null)?.src ?? null;
}

/** 胶片上的一处是哪一块；x、y 从胶片的左上角算 */
export function partAt(lines: readonly FilmLine[], high: number, gap: number, x: number, y: number): FilmPart {
  const { parts } = lines[Math.min(lines.length - 1, Math.max(0, Math.floor(y / (high + gap))))]!;
  return parts.find((one) => x <= one.x + one.w + gap / 2) ?? parts.at(-1)!;
}

/** 那一处是第几秒 */
export const timeIn = ({ from, to, x: left, w }: FilmPart, x: number): number =>
  Math.min(to - 0.05, Math.max(from, from + ((x - left) / w) * (to - from)));

/** 第几秒在胶片的哪里：第几行，离左边多远 */
export function spotAt(lines: readonly FilmLine[], seconds: number): { line: number; x: number } {
  const found = lines.findIndex((one) => seconds < one.parts.at(-1)!.to), line = found < 0 ? lines.length - 1 : found, { parts } = lines[line]!;
  const part = parts.find((one) => seconds < one.to) ?? parts.at(-1)!, along = Math.min(1, Math.max(0, (seconds - part.from) / (part.to - part.from)));
  return { line, x: part.x + part.w * along };
}
