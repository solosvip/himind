// 左边那束线：每个来源一根（或几根），从它的名字出来，顺着正文往下，到它讲到的那一面分出去，末端一片叶子。
// 只算位置；量页面、上颜色在外面。
import { clamp, mix, POINTS, type Ink, type Scene } from '../../strands';

export interface VineSource {
  key: string;
  /** 名字右边缘、它那一行的中线 */
  x: number;
  y: number;
  /** 查证翻过的网页，画得淡一些 */
  site: boolean;
  /** 它讲到哪几面 */
  facets: readonly string[];
}

export interface VineFacet {
  id: string;
  y: number;
  /** 这一面有几句说法：叶子多大 */
  claims: number;
}

export interface VineInks {
  line: Ink;
  lit: Ink;
  leaf: Ink;
  leafLit: Ink;
}

export function vineScene(
  sources: readonly VineSource[],
  facets: readonly VineFacet[],
  artLeft: number,
  lit: ReadonlySet<string>,
  litFacet: string | null,
  inks: VineInks,
): Scene {
  const at = new Map(facets.map((facet) => [facet.id, facet.y]));
  const lines = sources.flatMap((source, k) =>
    source.facets.filter((id) => at.has(id)).map((id) => ({ source, facet: id, k, to: at.get(id)! })),
  );
  const trunk = artLeft - 52, end = artLeft - 25;
  const gap = Math.min(2.1, 26 / Math.max(1, lines.length - 1));
  // 越早离开这束线的越靠右，谁也不穿过谁
  const order = [...lines].sort((a, b) => a.to - b.to || b.k - a.k);
  const strands = order.map((line, i) => {
    const { source, to } = line;
    const x = trunk + 13 - i * gap, from = source.y, start = source.x + 6;
    const down = to >= from ? 1 : -1, bend = Math.min(15, Math.abs(to - from) / 3);
    const a = from + bend * down, z = to - bend * down, straight = POINTS - 8;
    const path = [start, from, mix(start, x, 0.5), from, x - 9, from + 0.5 * down, x - 1, from + bend * 0.45 * down];
    for (let n = 0; n < straight; n++) path.push(x, mix(a, z, n / (straight - 1)));
    path.push(x + 1, to - bend * 0.45 * down, x + 8, to - 0.5 * down, mix(x, end, 0.6), to, end, to);
    const on = lit.has(source.key) && line.facet === litFacet;
    return {
      key: `${source.key}|${line.facet}`,
      kin: [line.facet],
      path: Float64Array.from(path),
      ink: on ? inks.lit : inks.line,
      width: on ? 1.6 : 0.8,
      alpha: on ? 1 : source.site ? 0.34 : 0.62,
      order: clamp((to - 200) / 1400, 0, 1),
      on,
    };
  });
  // 亮着的最后画，压在上面
  strands.sort((a, b) => Number(a.on) - Number(b.on));
  const leaves = facets.map((facet) => ({
    key: facet.id,
    under: [facet.id],
    x: end,
    y: facet.y,
    radius: 9 + Math.min(6, facet.claims) * 0.8,
    turn: 52,
    fill: facet.id === litFacet ? inks.leafLit : inks.leaf,
    vein: 0.35,
    alpha: 1,
  }));
  return { strands, leaves, dots: [] };
}
