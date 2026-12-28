// 把线、叶子、点画到画布上。停着的一幕（paint）和走动的每一帧（tween.ts）用的是这里同一套画法，停下来那一刻不会跳一下。
import { trace, type Path } from './curve';
import { leafPath, veinPath } from './leafShape';
import type { Dot, Ink, Leaf, Scene, Strand } from './scene';

export type Canvas = CanvasRenderingContext2D;

/** 看不出来的就不画了 */
const FAINT = 0.005;

const names = new Map<number, string>();
/** 颜色写成 CSS 认得的字，同一种只拼一次（一帧要用几百回） */
export function inkText(ink: Ink): string {
  const key = (Math.round(ink[0]) << 16) | (Math.round(ink[1]) << 8) | Math.round(ink[2]);
  let text = names.get(key);
  if (!text) names.set(key, (text = `rgb(${key >> 16} ${(key >> 8) & 255} ${key & 255})`)); // 样式例外：颜色是用的地方从令牌取来的，这里只拼成字
  return text;
}

/** 画线的笔：一根根画，挨着的几根同一个 stem、样子也一样的，攒成一笔。画完要 lift */
export function strandPen(ctx: Canvas) {
  let held: { stem: string | undefined; color: string; width: number; alpha: number } | null = null;
  const lift = () => {
    if (!held) return;
    ctx.globalAlpha = held.alpha;
    ctx.strokeStyle = held.color;
    ctx.lineWidth = held.width;
    ctx.stroke();
    held = null;
  };
  /** part 是画到几成 */
  const draw = (path: Path, ink: Ink, width: number, alpha: number, part = 1, stem?: string) => {
    if (alpha < FAINT || part <= 0) return;
    const color = inkText(ink);
    if (!held || stem === undefined || held.stem !== stem || held.color !== color || held.width !== width || held.alpha !== alpha) {
      lift();
      ctx.beginPath();
      held = { stem, color, width, alpha };
    }
    trace(ctx, path, part);
  };
  return { draw, lift };
}

/** 画一根线；part 是画到几成 */
export function drawStrand(ctx: Canvas, path: Path, ink: Ink, width: number, alpha: number, part = 1): void {
  const pen = strandPen(ctx);
  pen.draw(path, ink, width, alpha, part);
  pen.lift();
}

// 叶子的形状只算一次：半径 100 的画好存着，用的时候缩
const SIZE = 100;
let shapes: { face: Path2D; veins: Path2D } | null = null;
const shape = () => (shapes ??= { face: new Path2D(leafPath(SIZE)), veins: new Path2D(veinPath(SIZE, 7)) });

type LeafLook = Pick<Leaf, 'x' | 'y' | 'radius' | 'turn' | 'fill' | 'edge' | 'vein' | 'alpha'>;

export function drawLeaf(ctx: Canvas, leaf: LeafLook): void {
  if (leaf.alpha < FAINT || leaf.radius < 0.2) return;
  const { face, veins } = shape();
  const scale = leaf.radius / SIZE;
  ctx.save();
  ctx.translate(leaf.x, leaf.y);
  ctx.rotate((leaf.turn * Math.PI) / 180);
  ctx.scale(scale, scale);
  ctx.globalAlpha = leaf.alpha;
  ctx.fillStyle = inkText(leaf.fill);
  ctx.fill(face);
  if (leaf.edge) {
    ctx.strokeStyle = inkText(leaf.edge);
    ctx.lineWidth = 0.9 / scale;
    ctx.setLineDash([1.6 / scale, 1.7 / scale]);
    ctx.stroke(face);
    ctx.setLineDash([]);
  }
  if (leaf.vein > 0.01) {
    // 叶脉是把叶子挖掉一点、露出底下的纸：换哪种纸都对
    ctx.globalCompositeOperation = 'destination-out';
    ctx.globalAlpha = leaf.alpha * leaf.vein;
    ctx.lineWidth = 0.5 / scale;
    ctx.stroke(veins);
  }
  ctx.restore();
}

type DotLook = Pick<Dot, 'x' | 'y' | 'radius' | 'fill' | 'edge' | 'alpha'>;

export function drawDot(ctx: Canvas, dot: DotLook): void {
  if (dot.alpha < FAINT || dot.radius <= 0) return;
  ctx.beginPath();
  ctx.arc(dot.x, dot.y, dot.radius, 0, Math.PI * 2);
  ctx.globalAlpha = dot.alpha;
  ctx.fillStyle = inkText(dot.fill);
  ctx.fill();
  if (dot.edge) {
    ctx.strokeStyle = inkText(dot.edge);
    ctx.lineWidth = 0.8;
    ctx.stroke();
  }
}

/** 这根线从多高到多高（曲线不会越出骨架）：长页面一截一截画时，不经过这一截的不画 */
function touches(strand: Strand, top: number, bottom: number): boolean {
  let low = Infinity;
  let high = -Infinity;
  for (let i = 1; i < strand.path.length; i += 2) {
    const y = strand.path[i]!;
    if (y < low) low = y;
    if (y > high) high = y;
  }
  return low <= bottom && high >= top;
}

/** 停着的一幕：先线、后叶子、再点。band 是只画从多高到多高的那一截（长页面分成几块画布，各画各的） */
export function paint(ctx: Canvas, scene: Scene, band?: { top: number; bottom: number }): void {
  ctx.lineJoin = 'bevel';
  const pen = strandPen(ctx);
  for (const strand of scene.strands) {
    if (band && !touches(strand, band.top, band.bottom)) continue;
    pen.draw(strand.path, strand.ink, strand.width, strand.alpha, 1, strand.stem);
  }
  pen.lift();
  const near = (y: number, reach: number) => !band || (y + reach >= band.top && y - reach <= band.bottom);
  for (const leaf of scene.leaves) if (near(leaf.y, leaf.radius * 1.2)) drawLeaf(ctx, leaf);
  for (const dot of scene.dots) if (near(dot.y, dot.radius + 1)) drawDot(ctx, dot);
  ctx.globalAlpha = 1;
}

/** 把画布照屏幕的精细程度摆好大小，清空，坐标还是照网页的算 */
export function fitCanvas(canvas: HTMLCanvasElement, width: number, height: number, ratio = window.devicePixelRatio || 1): Canvas {
  const [w, h] = [Math.max(1, Math.round(width * ratio)), Math.max(1, Math.round(height * ratio))];
  if (canvas.width !== w) canvas.width = w;
  if (canvas.height !== h) canvas.height = h;
  const ctx = canvas.getContext('2d')!;
  ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
  ctx.clearRect(0, 0, width, height);
  return ctx;
}
