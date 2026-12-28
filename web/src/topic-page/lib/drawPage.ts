// 排好以后量一遍再画：左边那束线（怎么摆在 vine.ts），右边的依据摆多高，从点着的那一处牵过去的那根线。
import type { Claim } from '../../bridge';
import { inks } from '../../knowledge-tree';
import { fitCanvas, paint, type Scene } from '../../strands';
import { heldIn, sectionOf, type Chosen, type TopicPlan } from './plan';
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

/** 依据离窗口顶、窗口底（提问框在那儿）至少多远 */
const TOP = 16;
const BOTTOM = 96;
/** 右边那一栏顶上那一行的中线 */
export const HEAD = 11;
/** 牵到右边那一栏跟前停下，离它的字多远 */
export const SHORT = 13;

/** 节题、大字的中线：折成两行的照头一行算 */
export function middle(element: Element): number {
  const rect = element.getBoundingClientRect(), line = parseFloat(getComputedStyle(element).lineHeight) || rect.height;
  return rect.top + Math.min(rect.height, line) / 2;
}

/** 左边一个个来源的名字：右边缘在哪、那一行的中线在哪。坐标以整页的左上角为 0, 0 */
export const sourceRows = (page: HTMLElement) => {
  const origin = page.getBoundingClientRect();
  return [...page.querySelectorAll<HTMLElement>('.tp-src [data-src]')].map((element) => {
    const rect = element.getBoundingClientRect();
    return { key: element.dataset.src!, site: element.dataset.site !== undefined, x: rect.right - origin.left, y: rect.top + rect.height / 2 - origin.top };
  });
};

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

/** 画左边那束线，交回这一幕（坐标以整页的左上角为 0, 0），换页时照它走 */
export function drawVine(page: HTMLElement, canvas: HTMLCanvasElement, plan: TopicPlan, sites: Sites, chosen: Chosen | null): Scene {
  const origin = page.getBoundingClientRect(), art = page.querySelector('.tp-art')!, artLeft = artLeftOf(page);
  const held = new Map(plan.sections.flatMap((one) => (one.facet ? [[one.facet, heldIn(plan, one)] as const] : [])));
  const facets = [...art.querySelectorAll<HTMLElement>('[data-facet]')].map((element) => {
    const id = element.dataset.facet!;
    return { id, y: middle(element.querySelector('h2, .tp-cell > b') ?? element) - origin.top, claims: held.get(id)?.length ?? 0 };
  });
  const rows = sourceRows(page).map((row): VineSource => {
    const talks = (claim: Claim) => (row.site ? sites.of(claim).includes(row.key) : claim.supports.some((one) => one.item === row.key));
    return { ...row, facets: [...held].filter(([, claims]) => claims.some(talks)).map(([id]) => id) };
  });
  const claim = chosen ? plan.byId.get(chosen.claim) : undefined;
  const lit = new Set([...(claim?.supports.map((one) => one.item) ?? []), ...sites.of(claim)]);
  const scene = vineScene(rows, facets, artLeft, lit, chosen && claim ? sectionOf(plan, chosen) : null, vineInks());
  paint(vinePen(canvas, vineBox(page, rows, artLeft)), scene);
  return scene;
}

/** 右边的依据对着点着的那一处摆，摆不下时整块留在窗口里；交回从那一处牵过去的线 */
export function placeProof(page: HTMLElement, view: HTMLElement, panel: HTMLElement, chosen: Chosen): Thread | null {
  const origin = page.getBoundingClientRect(), art = page.querySelector('.tp-art')!, start = threadStart(art, chosen);
  if (!start) return null;
  const y = start.y - origin.top, rest = restingAt(view), lowest = rest + view.clientHeight - BOTTOM - panel.offsetHeight;
  const top = Math.max(rest + TOP, Math.min(y - HEAD, lowest));
  panel.style.top = `${top}px`;
  const to = { x: panel.getBoundingClientRect().left - origin.left - SHORT, y: top + HEAD };
  const d = wire({ x: start.x - origin.left, y }, art.getBoundingClientRect().right - origin.left, to);
  return { d, x: to.x + 1, y: to.y, height: page.offsetHeight };
}
