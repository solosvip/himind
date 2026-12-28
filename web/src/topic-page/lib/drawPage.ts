// 排好以后量一遍再画：左边那束线（怎么摆在 vine.ts），右边的依据摆多高，从点着的那一处牵过去的那根线。
import type { Claim } from '../../bridge';
import { inks } from '../../knowledge-tree';
import { fitCanvas, paint, type Scene } from '../../strands';
import { heldIn, sectionOf, type Chosen, type TopicPlan } from './plan';
import type { Sites } from './sites';
import { restingAt } from './slide';
import { threadStart } from './thread';
import { vineScene, type VineSource } from './vine';

export interface Thread {
  d: string;
  x: number;
  y: number;
  height: number;
}

/** 依据离窗口顶、窗口底（提问框在那儿）至少多远 */
const TOP = 16;
const BOTTOM = 96;
/** 依据那一栏顶上那一行的中线 */
const HEAD = 11;

/** 节题、大字的中线：折成两行的照头一行算 */
function middle(element: Element): number {
  const rect = element.getBoundingClientRect(), line = parseFloat(getComputedStyle(element).lineHeight) || rect.height;
  return rect.top + Math.min(rect.height, line) / 2;
}

/** 画左边那束线，交回这一幕（坐标以整页的左上角为 0, 0），换页时照它走 */
export function drawVine(page: HTMLElement, canvas: HTMLCanvasElement, plan: TopicPlan, sites: Sites, chosen: Chosen | null): Scene {
  const origin = page.getBoundingClientRect(), art = page.querySelector('.tp-art')!;
  // 细线对着屏幕的整格画才不发虚：整页在窗口里可能停在半格上
  const whole = (x: number) => Math.round(x) - origin.left;
  const artLeft = whole(art.getBoundingClientRect().left);
  const held = new Map(plan.sections.flatMap((one) => (one.facet ? [[one.facet, heldIn(plan, one)] as const] : [])));
  const facets = [...art.querySelectorAll<HTMLElement>('[data-facet]')].map((element) => {
    const id = element.dataset.facet!;
    return { id, y: middle(element.querySelector('h2, .tp-cell > b') ?? element) - origin.top, claims: held.get(id)?.length ?? 0 };
  });
  const rows = [...page.querySelectorAll<HTMLElement>('.tp-src [data-src]')].map((element): VineSource => {
    const key = element.dataset.src!, site = element.dataset.site !== undefined, rect = element.getBoundingClientRect();
    const talks = (claim: Claim) => (site ? sites.of(claim).includes(key) : claim.supports.some((one) => one.item === key));
    return {
      key,
      x: rect.right - origin.left,
      y: rect.top + rect.height / 2 - origin.top,
      site,
      facets: [...held].filter(([, claims]) => claims.some(talks)).map(([id]) => id),
    };
  });
  const claim = chosen ? plan.byId.get(chosen.claim) : undefined;
  const lit = new Set([...(claim?.supports.map((one) => one.item) ?? []), ...sites.of(claim)]);
  const colors = inks();
  const scene = vineScene(rows, facets, artLeft, lit, chosen && claim ? sectionOf(plan, chosen) : null, {
    line: colors.ink,
    lit: colors.silk[1],
    leaf: colors.leaf[1],
    leafLit: colors.leaf[3],
  });
  const left = whole(origin.left + Math.min(...rows.map((row) => row.x), artLeft - 60)), width = artLeft - left;
  const ctx = fitCanvas(canvas, width, page.offsetHeight);
  Object.assign(canvas.style, { left: `${left}px`, width: `${width}px`, height: `${page.offsetHeight}px` });
  ctx.translate(-left, 0);
  paint(ctx, scene);
  return scene;
}

/** 右边的依据对着点着的那一处摆，摆不下时整块留在窗口里；交回从那一处牵过去的线 */
export function placeProof(page: HTMLElement, view: HTMLElement, panel: HTMLElement, chosen: Chosen): Thread | null {
  const origin = page.getBoundingClientRect(), art = page.querySelector('.tp-art')!, start = threadStart(art, chosen);
  if (!start) return null;
  const y = start.y - origin.top, rest = restingAt(view), lowest = rest + view.clientHeight - BOTTOM - panel.offsetHeight;
  const top = Math.max(rest + TOP, Math.min(y - HEAD, lowest));
  panel.style.top = `${top}px`;
  const from = start.x - origin.left, to = panel.getBoundingClientRect().left - origin.left - 13, end = top + HEAD;
  const bend = Math.max(from + 10, art.getBoundingClientRect().right - origin.left + 14);
  const d =
    Math.abs(end - y) < 2
      ? `M${from} ${y}L${to} ${y}`
      : `M${from} ${y}L${bend} ${y}C${bend + (to - bend) * 0.55} ${y} ${bend + (to - bend) * 0.45} ${end} ${to} ${end}`;
  return { d, x: to + 1, y: end, height: page.offsetHeight };
}
