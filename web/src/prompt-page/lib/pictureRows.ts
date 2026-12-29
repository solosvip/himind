// 图片那面墙的一组怎么分成一排排：从最旧的一头起 24 张一段，各排各的——又存了新的，只有最前面那段跟着重排，以前排好的不动。
// 分法照一档一档的宽高定（换档才重分），摆的时候照真的宽：拖窗口时图跟着长大缩小，不会每挪一点就换一次排法。算过的记着。
import type { Prompt } from '../../bridge';
import { bandBoxes, bandsOf, mosaicSizes, type Band } from './mosaic';
import { alignRows } from './seams';
import type { WallRow } from './wallPlan';

const SOME = 24;
const WIDE_STEP = 160, HIGH_STEP = 120;
/** 记着的段数：一千张图是四十来段，换过几档宽也放得下 */
const KEEP = 400;
const known = new Map<string, readonly Band[]>();

/** 照多宽、多高挑排法 */
export interface Tier {
  width: number;
  view: number;
}

const step = (size: number, by: number) => Math.max(by, Math.round(size / by) * by);
export const tierOf = (width: number, view: number): Tier => ({ width: step(width, WIDE_STEP), view: step(view, HIGH_STEP) });

function bandsFor(ratios: readonly number[], papers: readonly boolean[], tier: Tier, gap: number): readonly Band[] {
  const name = `${tier.width}|${tier.view}|${gap}|${ratios.map((one, index) => one.toFixed(3) + (papers[index] ? 'p' : '')).join()}`, before = known.get(name);
  if (before) {
    // 刚用过的排到最后，满了先扔最久没用的
    known.delete(name);
    known.set(name, before);
    return before;
  }
  const bands = bandsOf(ratios, mosaicSizes(tier.width, tier.view, gap), papers);
  known.set(name, bands);
  if (known.size > KEEP) known.delete(known.keys().next().value!);
  return bands;
}

/** 特别长、特别扁的，墙上夹到这么多（多出来的裁掉，点开看是全的）：不夹住，一排里别的图会被挤得没法摆 */
const SLIMMEST = 1 / 3, WIDEST = 3.5;
export const wallRatio = ({ width, height }: { width: number; height: number }) => Math.min(WIDEST, Math.max(SLIMMEST, width / height));

/** 为了把缝对齐，一张的宽高比最多差这么多：每边裁掉三个百分点上下，看不出来 */
const CROP = 0.07;

/** papers：哪几张是没有配图的，不让它们排得最大 */
export function pictureRows(ratios: readonly number[], width: number, tier: Tier, gap: number, papers: readonly boolean[] = []): WallRow[] {
  const sizes = mosaicSizes(tier.width, tier.view, gap), rows: WallRow[] = [], starts: number[] = [];
  let first = ratios.length % SOME;
  // 最前面剩得太少，凑不成一排，和下一段一起排
  if (first && first < sizes.from && ratios.length > first) first += SOME;
  for (let from = 0, to = first || SOME; from < ratios.length; from = to, to += SOME) {
    const some = ratios.slice(from, to);
    for (const band of bandsFor(some, papers.slice(from, to), tier, gap)) {
      rows.push(bandBoxes(band, some, width, { gap, few: sizes.few }));
      starts.push(from + band.from);
    }
  }
  return alignRows(rows, gap, (row, index, { w, h }) => Math.abs(Math.log(w / h / ratios[starts[row]! + index]!)) <= CROP);
}

/** 一条里的一张图 */
export interface Shot {
  /** 墙上画的（裁掉白边的小图），和它的宽高 */
  small: string | null;
  width: number;
  height: number;
  /** 点开看的原样，和它的宽高 */
  full: string | null;
  fullWidth: number;
  fullHeight: number;
  /** 整张拼图，前面那一张是从它上面切下来的一格 */
  sheet: boolean;
}

/** 还不知道多大的当它是横的 4:3 */
const UNKNOWN = { width: 1200, height: 900 };

/** 图片提示词的效果图；一张都没有的是空的 */
export function shotsOf({ media }: Pick<Prompt, 'media'>): Shot[] {
  const some = media.filter((one) => one.role === 'image');
  return (some.length ? some : media.filter((one) => one.role === 'cover')).map(({ src, url, small, width, height, sheet }) => {
    const full = src ?? url, own = width && height ? { width, height } : (small ?? UNKNOWN);
    const seen = small ?? { src: full, ...own };
    return { small: seen.src, width: seen.width, height: seen.height, full, fullWidth: own.width, fullHeight: own.height, sheet };
  });
}

/** 在墙上左右划能翻到的是第几张：整张拼图是出处，点开了才看 */
export const wallFaces = (shots: readonly Shot[]) => shots.flatMap((one, index) => (one.sheet ? [] : [index]));

/** 平常见到的长宽比，差一点点的也叫这个名字：1080×603 说成 16:9 */
const NAMES = [[1, 1], [4, 5], [5, 4], [3, 4], [4, 3], [2, 3], [3, 2], [9, 16], [16, 9], [21, 9], [1, 2], [2, 1], [4, 1], [1, 4]] as const;
export function ratioName(width: number, height: number): string {
  const off = ([a, b]: readonly [number, number]) => Math.abs(Math.log(width / height / (a / b)));
  return NAMES.reduce((best, one) => (off(one) < off(best) ? one : best)).join(':');
}
