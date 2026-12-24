// 换页时的过渡。换页前一刻把旧页的线、叶子和名字拍下来，画在盖住整扇窗口的一张画布上；新页画好了，从旧的走到新的，走完撤掉画布。
// 系统开了「减弱动态效果」、新页迟迟没画出来、走到一半窗口变了：直接换页。
import { navBeforeChange, type Page } from '../../nav';
import { measureLetters, movedScene, tween, type Letter, type Scene, type Tween } from '../../strands';
import { nameMoves, walkable, wayOf, type Names, type Point } from './plan';
import './walk.css';

export interface WalkPage {
  /** 这一页是哪一处（主题、主干、分支的号；整棵树是空的） */
  id: string;
  /** 这一页的外框：走动只画在它里面；写着名字、换页要飞过去的元素带 data-walk="号" */
  root: Element;
  /** 线和叶子的坐标以它左上角为 0, 0 */
  origin: Element;
  scene: Scene;
  /** 名字认不出的那些（树上的叶子）在这一页的哪儿，坐标同 scene */
  spot?(id: string): Point | null;
}

interface Shot {
  id: string;
  scene: Scene;
  names: Names;
  /** 要找的那一处在画布的哪儿 */
  focus: Point | null;
}

/** 新一页这么久还没画出来（数据没到）就不走了 */
const WAIT_MS = 600;
/** 短过这么久的走动看不出来，不走 */
const LEAST_MS = 40;

let page: WalkPage | null = null;
interface Walk {
  from: Shot;
  to: string;
  ms: number;
  canvas: HTMLCanvasElement;
  /** 画布左上角在窗口的哪儿：前后两页都照它换坐标 */
  corner: DOMRect;
  timer: number;
  frame: number;
}
let going: Walk | null = null;
let unwatch: (() => void) | null = null;

const idOf = (at: Page) => at.path[1] ?? '';

function duration(): number {
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) return 0;
  const style = getComputedStyle(document.documentElement);
  return parseFloat(style.getPropertyValue('--t-walk')) * parseFloat(style.getPropertyValue('--motion-scale')) || 0;
}

/** 拍下一页现在的样子（坐标换成画布的），顺带找 wanted 在哪儿 */
function shot(at: WalkPage, wanted: string, corner: DOMRect): Shot {
  const origin = at.origin.getBoundingClientRect();
  const [left, top] = [origin.left - corner.left, origin.top - corner.top];
  const moved = (x: number, y: number): Point => [x - corner.left, y - corner.top];
  const names = new Map<string, Letter[]>();
  let named: Point | null = null;
  for (const element of at.root.querySelectorAll<HTMLElement>('[data-walk]')) {
    const id = element.dataset.walk!;
    const box = element.getBoundingClientRect();
    if (id === wanted && !named) named = moved(box.left + box.width / 2, box.top + box.height / 2);
    // 滚出窗口的名字看不见，不用飞
    if (names.has(id) || box.bottom < 0 || box.top > window.innerHeight) continue;
    // 被省略号截掉的那几个字原来看不见：先透明着，飞起来才淡出来
    const cut = element.scrollWidth > element.clientWidth && element.clientWidth ? box.right : Infinity;
    const letters = measureLetters(element).map((letter) => {
      const [x, y] = moved(letter.x, letter.y);
      return { ...letter, x, y, alpha: letter.x + letter.size > cut ? 0 : letter.alpha };
    });
    if (letters.length) names.set(id, letters);
  }
  const spot = at.spot?.(wanted);
  const focus: Point | null = spot ? [spot[0] + left, spot[1] + top] : named;
  return { id: at.id, scene: movedScene(at.scene, left, top), names, focus };
}

function draw(canvas: HTMLCanvasElement, move: Tween, t: number) {
  const ctx = canvas.getContext('2d')!;
  const ratio = window.devicePixelRatio || 1;
  ctx.setTransform(1, 0, 0, 1, 0, 0);
  ctx.clearRect(0, 0, canvas.width, canvas.height);
  ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
  move.draw(ctx, t, ratio);
}

function stop() {
  if (!going) return;
  window.clearTimeout(going.timer);
  cancelAnimationFrame(going.frame);
  going.canvas.remove();
  delete document.documentElement.dataset.kbWalking;
  going = null;
}

/**
 * 走进来的那一页没有画、只有一句话（没要到、还没有内容）：它一出来就叫，旧页的画马上撤掉，不盖在字上等到超时。
 * 半路又换了别的页、系统设了减弱动态，这里自己会处理，不用叫
 */
export const dropWalk = stop;

/** 换页前一刻（画面还是旧的那一页）。先量完、画好，最后才往页面上放：放上去以后再量，浏览器要把整扇窗口重算一遍 */
function leave(from: Page, to: Page) {
  stop();
  const ms = duration();
  if (!page || !walkable(from) || !walkable(to) || ms < LEAST_MS) return;
  // 换页时整栏都重建，新页画好以前画布先盖在原处
  const corner = page.root.getBoundingClientRect();
  const canvas = document.createElement('canvas');
  const ratio = window.devicePixelRatio || 1;
  canvas.className = 'kb-walk';
  canvas.width = Math.round(corner.width * ratio);
  canvas.height = Math.round(corner.height * ratio);
  Object.assign(canvas.style, { left: `${corner.left}px`, top: `${corner.top}px`, width: `${corner.width}px`, height: `${corner.height}px` });
  const before = shot(page, idOf(to), corner);
  // 先停在旧页的样子上
  draw(canvas, tween(before.scene, before.scene, { letters: [...before.names.values()].map((one) => [one, one]) }), 0);
  document.body.append(canvas);
  document.documentElement.dataset.kbWalking = '';
  going = { from: before, to: idOf(to), ms, canvas, corner, timer: window.setTimeout(stop, WAIT_MS), frame: 0 };
}

/** 新页好了：画布挪进它那一栏，垫在字和提问框下面 */
function tuckUnder({ canvas, corner }: Walk, host: Element) {
  const at = host.getBoundingClientRect();
  host.append(canvas);
  canvas.dataset.under = '';
  canvas.style.left = `${corner.left - at.left}px`;
  canvas.style.top = `${corner.top - at.top}px`;
}

function arrive() {
  const walk = going;
  if (!walk || walk.frame || page?.id !== walk.to) return;
  window.clearTimeout(walk.timer);
  // 等一帧：这一页滚回原处、字都排好了再拍
  walk.frame = requestAnimationFrame((start) => {
    if (!page) return stop();
    const after = shot(page, walk.from.id, walk.corner);
    tuckUnder(walk, page.root.parentElement!);
    const way = wayOf(walk.from.focus, after.focus);
    const move = tween(walk.from.scene, after.scene, { ...way, letters: nameMoves(walk.from.names, after.names, way) });
    const step = (now: number) => {
      const t = Math.min(1, Math.max(0, (now - start) / walk.ms));
      if (t >= 1) return stop();
      draw(walk.canvas, move, t);
      walk.frame = requestAnimationFrame(step);
    };
    step(start);
  });
}

/** 一页画好了（或者重画了）交过来；返回的那个在这一页撤掉时叫 */
export function showWalkPage(next: WalkPage): () => void {
  if (!unwatch) window.addEventListener('resize', stop);
  // 每回都重新排到最后：新页自己也要在换页前一刻记点东西（滚到哪了），它先量完，这里才往页面上放画布
  unwatch?.();
  unwatch = navBeforeChange(leave);
  page = next;
  arrive();
  return () => {
    if (page === next) page = null;
  };
}
