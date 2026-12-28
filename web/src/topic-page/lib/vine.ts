// 左边那束线：一个来源一根，从它的名字出来，顺着正文往下，讲到哪一节就在哪一节分出去，末端一片叶子。
// 查证翻过的网页平时不画线：点中的那一句用到哪几处，才从那几处牵过来，汇成一根再分出去，不然十来根挨着会糊成一条带子。
// 只算位置；量页面、上颜色在外面（drawPage.ts）。
import { clamp, mix, POINTS, type Ink, type Scene, type Strand } from '../../strands';

export interface VineSource {
  key: string;
  /** 名字右边缘、它那一行的中线 */
  x: number;
  y: number;
  /** 查证翻过的网页 */
  site: boolean;
  /** 它讲到哪几节 */
  facets: readonly string[];
}

export interface VineFacet {
  id: string;
  y: number;
  /** 这一节有几句说法：叶子多大 */
  claims: number;
  /** 要当心的：叶子是红的 */
  red?: boolean;
}

export interface VineInks {
  line: Ink;
  lit: Ink;
  leaf: Ink;
  leafLit: Ink;
  red: Ink;
}

/** 竖着那一段的最右边离正文多远；落在半个像素上，细线才不发虚 */
const TRUNK = 39.5;
/** 线头、叶柄离正文多远 */
const END = 25;
/** 两根之间空多少；挤不下时整束最多这么宽 */
const GAP = 3;
const BUNDLE = 26;
/** 两头高低差不到这么多的，不先拐弯竖着走，斜着过去；斜的那一段左右各占多宽 */
const SLANT = 24;
const HALF = 14;

/** 竖着那几根从右往左第 i 根离最右边多远：多于九根的靠紧一点 */
function shift(i: number, many: number): number {
  return i * (many > 9 ? Math.min(2, BUNDLE / (many - 1)) : GAP);
}

/** 从来源牵到一片叶子的那条骨架；x 是它竖着那一段在哪 */
function bone(start: number, from: number, x: number, to: number, end: number): Float64Array {
  if (Math.abs(to - from) < SLANT) {
    const slope = Array.from({ length: POINTS - 2 }, (_, n) => n / (POINTS - 3));
    const left = Math.max(start, x - HALF), bend = slope.flatMap((t) => [mix(left, x + HALF, t), mix(from, to, t * t * (3 - 2 * t))]);
    return Float64Array.from([start, from, ...bend, end, to]);
  }
  const down = to >= from ? 1 : -1, bend = Math.min(15, Math.abs(to - from) / 3);
  const a = from + bend * down, z = to - bend * down, straight = POINTS - 8;
  // 来源多了，靠左的几根紧挨着名字：拐弯跟着收小，不往回绕
  const turn = Math.min(9, (x - start) / 2);
  const path = [start, from, mix(start, x - turn, 0.5), from, x - turn, from + 0.5 * down, x - turn / 9, from + bend * 0.45 * down];
  for (let n = 0; n < straight; n++) path.push(x, mix(a, z, n / (straight - 1)));
  path.push(x + 1, to - bend * 0.45 * down, x + 8, to - 0.5 * down, mix(x, end, 0.6), to, end, to);
  return Float64Array.from(path);
}

export function vineScene(
  sources: readonly VineSource[],
  facets: readonly VineFacet[],
  artLeft: number,
  lit: ReadonlySet<string>,
  litFacets: ReadonlySet<string>,
  inks: VineInks,
): Scene {
  const at = new Map(facets.map((facet) => [facet.id, facet.y]));
  const isLit = (source: VineSource, facet: string) => litFacets.has(facet) && lit.has(source.key);
  const vines = sources.flatMap((source) => {
    const to = source.facets.filter((id) => at.has(id) && (!source.site || isLit(source, id)));
    return to.length ? [{ source, to, lane: source.site ? 'site' : source.key }] : [];
  });
  // 越靠上的来源拐得越靠右：弯道一层套一层，谁也不穿过谁
  const lanes = [...new Set(vines.map((one) => one.lane))];
  const strands = [false, true].flatMap((on) =>
    lanes.flatMap((lane, i): Strand[] => {
      const own = vines
        .filter((one) => one.lane === lane)
        .flatMap(({ source, to }) => to.filter((id) => isLit(source, id) === on).map((id) => ({ source, id })));
      // 同一根的几个分岔一起起步
      const order = clamp((Math.min(...own.map(({ id }) => at.get(id)!)) - 200) / 1400, 0, 1);
      return own.map(({ source, id }) => ({
        key: `${source.key}|${id}`,
        kin: [id],
        stem: `${lane}|${on}`,
        path: bone(source.x + 6, source.y, artLeft - TRUNK - shift(i, lanes.length), at.get(id)!, artLeft - END),
        ink: on ? inks.lit : inks.line,
        width: on ? 1.6 : 0.8,
        alpha: on ? 1 : 0.26,
        order,
      }));
    }),
  );
  const leaves = facets.map((facet) => ({
    key: facet.id,
    under: [facet.id],
    x: artLeft - END,
    y: facet.y,
    radius: 9 + Math.min(6, facet.claims) * 0.8,
    turn: 52,
    fill: facet.red ? inks.red : litFacets.has(facet.id) ? inks.leafLit : inks.leaf,
    vein: 0.35,
    alpha: 1,
  }));
  return { strands, leaves, dots: [] };
}
