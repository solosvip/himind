// 排好以后量一遍再画：左边那束线（怎么摆在 vine.ts），右边的依据摆多高，从点着的那一处牵过去的那根线。
import type { Claim } from '../../bridge';
import { inks } from '../../knowledge-tree';
import { reducedMotion, tokenMs } from '../../parts';
import { EMPTY_SCENE, fitCanvas, paint, tween, type Scene, type Tween } from '../../strands';
import { heldIn, type Chosen, type TopicPlan } from './plan';
import type { Sites } from './sites';
import { restingAt } from './slide';
import { threadStart, wire } from './thread';
import { vineScene, type VineInks, type VineSource } from './vine';

export interface Thread {
  d: string;
  x: number;
  y: number;
  height: number;
}

/** 依据离窗口顶、窗口底（框在那儿）至少多远 */
const TOP = 16;
const BOTTOM = 96;
/** 右边那一栏顶上那一行的中线 */
export const HEAD = 11;
/** 最上面是助手刚改过的那张小卡时，它题目那一行的中线 */
const NOTE_HEAD = 26;
/** 牵到右边那一栏跟前停下，离它的字多远 */
export const SHORT = 13;

/** 节题、大字的中线：折成两行的照头一行算 */
export function middle(element: Element): number {
  const rect = element.getBoundingClientRect(), line = parseFloat(getComputedStyle(element).lineHeight) || rect.height;
  return rect.top + Math.min(rect.height, line) / 2;
}

/** 一节里哪几个字对着左边那片叶子：收成一行的认节名，有节题的认节题，没有的认头一条结论、头一格的大字 */
const headOf = (section: Element): Element =>
  section.querySelector('h2 button > span') ?? section.querySelector('h2, .tp-label, .tp-cell > b, .tp-take > b') ?? section;

/** 左边的一行：右边缘在哪、中线在哪，坐标以整页的左上角为 0, 0。平常一行一处，「还有几处」那一行替收着的几处 */
interface SourceRow {
  key: string;
  holds: readonly string[];
  site: boolean;
  x: number;
  y: number;
}

export const sourceRows = (page: HTMLElement): SourceRow[] => {
  const origin = page.getBoundingClientRect();
  const rows = [...page.querySelectorAll<HTMLElement>('.tp-src [data-src]')].map((element) => {
    const rect = element.getBoundingClientRect(), key = element.dataset.src!, site = element.dataset.site !== undefined;
    // 名字下面还有一行标题的，对着名字那一行
    const name = (element.querySelector('.tp-from > span:not(.icon)') ?? element).getBoundingClientRect();
    return { key, holds: site ? key.split(' ') : [key], site, x: rect.right - origin.left, y: name.top + name.height / 2 - origin.top };
  });
  // 正往回收的几行还在页上，已经算在「还有几处」里了
  const folded = new Set(rows.filter((row) => row.holds.length > 1).flatMap((row) => row.holds));
  return rows.filter((row) => !folded.has(row.key));
};

/** 亮着的几处在哪几行 */
export const litRows = (rows: readonly SourceRow[], lit: ReadonlySet<string>) =>
  new Set(rows.filter((row) => row.holds.some((key) => lit.has(key))).map((row) => row.key));

/** 细线对着屏幕的整格画才不发虚：整页在窗口里可能停在半格上 */
export const artLeftOf = (page: HTMLElement) => Math.round(page.querySelector('.tp-art')!.getBoundingClientRect().left) - page.getBoundingClientRect().left;

export function vineInks(): VineInks {
  const { ink, silk, leaf, red } = inks();
  return { line: ink, lit: silk[1], leaf: leaf[1], leafLit: leaf[3], red };
}

/** 画布摆在哪、多大：从最左边那个名字到正文跟前，和整页一样高 */
export interface VineBox {
  left: number;
  width: number;
  height: number;
}

export function vineBox(page: HTMLElement, rows: readonly { x: number }[], artLeft: number): VineBox {
  const origin = page.getBoundingClientRect(), left = Math.round(origin.left + Math.min(...rows.map((row) => row.x), artLeft - 60)) - origin.left;
  return { left, width: artLeft - left, height: page.offsetHeight };
}

/** 把画布摆好、清空，拿笔：坐标照整页算 */
export function vinePen(canvas: HTMLCanvasElement, { left, width, height }: VineBox) {
  const pen = fitCanvas(canvas, width, height);
  Object.assign(canvas.style, { left: `${left}px`, width: `${width}px`, height: `${height}px` });
  pen.translate(-left, 0);
  return pen;
}

/** 量好的一束线：画布摆在哪，线怎么走（坐标以整页的左上角为 0, 0），换页时也照它走 */
export interface Drawn {
  box: VineBox;
  scene: Scene;
}

export const paintVine = (canvas: HTMLCanvasElement, { box, scene }: Drawn) => paint(vinePen(canvas, box), scene);

/** 按存入顺序换一步时，原来就有的线和字在前几成时间里站定，后面留给新长出来的 */
export const SETTLE = 0.7;

/** 前后两幕里一样的那几根挪过去，新来的从自己那个来源长出来：不从别的来源那里分 */
const alone = (scene: Scene): Scene => ({ ...scene, strands: scene.strands.map((one) => ({ ...one, kin: [] })) });

/** 线从 from 那一幕走到现在这一幕，没有就从来源一根根长出来；now 是现在该画成什么样，路上变了照新的接着长。交回半路停下用的 */
export function growVine(canvas: HTMLCanvasElement, now: () => Drawn | null, done: () => void, from: Scene = EMPTY_SCENE): () => void {
  const lasts = tokenMs('--t-walk');
  // 从下一帧起算，和正文里挪着的那几样同时起步
  let made: { of: Drawn; tween: Tween } | null = null, frame = 0, began = Infinity;
  const step = (time: number) => {
    const drawn = now(), t = Math.min(1, Math.max(0, time - began) / lasts);
    if (!drawn || t >= 1) return done();
    if (made?.of !== drawn) made = { of: drawn, tween: tween(alone(from), alone(drawn.scene), { enter: 'grow', spread: 0, settle: SETTLE }) };
    made.tween.draw(vinePen(canvas, drawn.box), t, window.devicePixelRatio || 1);
    frame = requestAnimationFrame((next) => {
      began = Math.min(began, next);
      step(next);
    });
  };
  if (reducedMotion()) done();
  else step(0);
  return () => cancelAnimationFrame(frame);
}

/** 亮着的：哪几个来源（收藏、查证翻过的几处）到哪几节的线 */
export interface Lit {
  sources: ReadonlySet<string>;
  facets: ReadonlySet<string>;
}

/** 量好左边那束线 */
export function measureVine(page: HTMLElement, plan: TopicPlan, sites: Sites, lit: Lit): Drawn {
  const origin = page.getBoundingClientRect(), art = page.querySelector('.tp-art')!, artLeft = artLeftOf(page);
  const held = new Map(plan.sections.flatMap((one) => (one.facet ? [[one.facet, heldIn(plan, one)] as const] : [])));
  const facets = [...art.querySelectorAll<HTMLElement>('[data-facet]')].map((element) => {
    const id = element.dataset.facet!;
    return { id, y: middle(headOf(element)) - origin.top, claims: held.get(id)?.length ?? 0 };
  });
  const listed = sourceRows(page), rows = listed.map((row): VineSource => {
    const talks = (claim: Claim) => (row.site ? sites.of(claim).some((key) => row.holds.includes(key)) : claim.supports.some((one) => one.item === row.key));
    return { ...row, facets: [...held].filter(([, claims]) => claims.some(talks)).map(([id]) => id) };
  });
  return { box: vineBox(page, rows, artLeft), scene: vineScene(rows, facets, artLeft, litRows(listed, lit.sources), lit.facets, vineInks()) };
}

/** 右边的依据对着点着的那一处摆，摆不下时整块留在窗口里；那一处已经滚出窗口的，跟着它留在原处，不追到眼前来。交回从那一处牵过去的线 */
export function placeProof(page: HTMLElement, view: HTMLElement, panel: HTMLElement, chosen: Chosen): Thread | null {
  const origin = page.getBoundingClientRect(), art = page.querySelector('.tp-art')!, start = threadStart(art, chosen);
  if (!start) return null;
  const y = start.y - origin.top, rest = restingAt(view), lowest = rest + view.clientHeight - BOTTOM - panel.offsetHeight;
  const seen = y >= rest && y <= rest + view.clientHeight;
  const head = panel.firstElementChild?.matches('.tp-note') ? NOTE_HEAD : HEAD;
  const top = seen ? Math.max(rest + TOP, Math.min(y - head, lowest)) : Math.max(TOP, y - head);
  panel.style.top = `${top}px`;
  const to = { x: panel.getBoundingClientRect().left - origin.left - SHORT, y: top + head };
  const d = wire({ x: start.x - origin.left, y }, art.getBoundingClientRect().right - origin.left, to);
  return { d, x: to.x + 1, y: to.y, height: page.offsetHeight };
}
