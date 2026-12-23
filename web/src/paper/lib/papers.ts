// 纸（DESIGN.md「骨架」纸一节，照新原型 纸.js）：整扇窗口共用一张纸，在设置「外观」里换。有哪几种纸就是这一份名单，
// 加一种纸＝先把颜色写进 DESIGN.md 的令牌区，再在 PAPERS 里加一行（后台只照原样记名字，不认名单）。
// 每种纸是一个颜色，或者从上往下渐变的几个颜色（都是不透的，拉满是整张纸）；各记各的不透明度（MIN_ALPHA～MAX_ALPHA），第一次用都是拉满；
// 不透明度直接算进颜色里：拉满是整张纸，往回拉透出底下的玻璃。
// 最透只到 75%：系统的玻璃后面一暗就跟着暗，纸再透，纸上的次要小字在选中的那一行上就不到 4.5:1（DESIGN.md「骨架」）。
// 后台记着名单里没有的纸当白纸，记着比 75% 还透的当 75%。

/** 纸从上往下的一个颜色（令牌名），渐变的可以带停在多远（也是令牌名） */
export interface PaperStop {
  color: string;
  at?: string;
}

export interface Paper {
  /** 存进后台的名字（小写字母、数字、连字符） */
  id: string;
  /** 设置里写的名字 */
  name: string;
  /** 从上往下的颜色：一个是整张单色，几个是渐变 */
  stops: readonly [PaperStop, ...PaperStop[]];
}

// 白排第一（待定第 45 张，用户定）：没选过的人用的就是白纸，打开「外观」选着的是第一块
export const PAPERS: readonly [Paper, ...Paper[]] = [
  { id: 'white', name: '白', stops: [{ color: '--paper-white' }] },
  { id: 'mi', name: '米灰', stops: [{ color: '--paper-mi' }] },
  { id: 'blue', name: '淡蓝', stops: [{ color: '--paper-blue-top' }, { color: '--paper-white', at: '--paper-blue-stop' }] },
];

/** 没选过是白纸拉满（2026-11-10 用户定）：打开就是一扇不透的白窗口 */
export const DEFAULT_PAPER = 'white';
export const MIN_ALPHA = 75;
export const MAX_ALPHA = 100;

/** 名单里的这种纸；名单里没有（后台记着的是以后删掉的纸）当默认的白纸 */
export function paperById(id: string): Paper {
  return PAPERS.find((paper) => paper.id === id) ?? PAPERS.find((paper) => paper.id === DEFAULT_PAPER) ?? PAPERS[0];
}

/** 这种纸现在的不透明度：调过的照调过的（夹在两头之间），没调过的拉满 */
export function alphaOf(paper: Paper, alphas: Readonly<Record<string, number>>): number {
  const tuned = alphas[paper.id];
  return tuned === undefined ? MAX_ALPHA : Math.min(MAX_ALPHA, Math.max(MIN_ALPHA, Math.round(tuned)));
}

/** 铺在窗口上的那一层（--paper-layer）：拉满就是令牌的颜色，往回拉按不透明度和透明混；单色的也画成两头一样的渐变 */
export function paperLayer(paper: Paper, alpha: number): string {
  const color = (token: string) => (alpha >= MAX_ALPHA ? `var(${token})` : `color-mix(in srgb, var(${token}) ${alpha}%, transparent)`);
  const stops = paper.stops.map((stop) => color(stop.color) + (stop.at ? ` var(${stop.at})` : ''));
  return `linear-gradient(${(stops.length > 1 ? stops : [stops[0], stops[0]]).join(', ')})`;
}

/** 纸透不透出底板的玻璃：往回拉过就透 */
export function seesThrough(alpha: number): boolean {
  return alpha < MAX_ALPHA;
}
