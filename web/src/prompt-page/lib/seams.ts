// 挨着的两条缝只差一点点的，对到一条线上：一排排、一块块各自算出来的缝，有时上下只差几像素，看着像没对齐。
// 从最下面一排往上对，下面的（旧的）不动，上面的挪过去：缝左边那几格宽一点，右边的窄一点，四边照旧是齐的，缝照旧一样宽。
// 差得多的本来就是两条缝，不动；挪了有哪一格要裁掉太多的（fits 说不行），也不动。只算数，不碰页面。
import type { Box } from './mosaic';
import type { WallRow } from './wallPlan';

/** 差这么多像素以内的算没对齐 */
const NEAR = 12;

/** 第几排的第几格变成这么大，行不行 */
type Fits = (row: number, index: number, box: Box) => boolean;

/** 一条竖缝：从 from 到 to，右边那几格从 at 起。一排没铺满的，它最右边也算一条，后面没有格子 */
interface Seam {
  at: number;
  from: number;
  to: number;
  before: number[];
  after: number[];
}

export function alignRows(rows: readonly WallRow[], gap: number, fits: Fits = () => true): WallRow[] {
  const width = Math.max(...rows.flatMap((one) => one.boxes.map((box) => box.x + box.w))), done: WallRow[] = [];
  /** 下面那一排顶上的几条缝在哪 */
  let under: readonly number[] = [];
  for (let row = rows.length - 1; row >= 0; row--) {
    const one = rows[row]!, ok = (index: number, box: Box) => fits(row, index, box);
    // 横着的缝只和这一排里挨着的对：躺倒了照竖的算
    const level = align(one.boxes.map(flip), [], one.height, gap, (index, box) => ok(index, flip(box))).map(flip);
    const boxes = align(level, under, width, gap, ok);
    under = seamsOf(boxes, width, gap).filter((seam) => seam.from === 0).map((seam) => seam.at);
    done.unshift({ ...one, boxes });
  }
  return done;
}

const flip = ({ x, y, w, h }: Box): Box => ({ x: y, y: x, w: h, h: w });

/** 一排里从下往上，每条缝对到它正下面那条；under 是再下面一排的 */
function align(was: readonly Box[], under: readonly number[], width: number, gap: number, fits: (index: number, box: Box) => boolean): Box[] {
  const boxes = [...was], seams = seamsOf(boxes, width, gap).sort((a, b) => b.to - a.to);
  for (const seam of seams) {
    const lowest = !boxes.some((one) => one.y >= seam.to && one.x < seam.at && one.x + one.w + gap >= seam.at);
    const below = lowest ? under : seams.filter((one) => one.from === seam.to + gap).map((one) => one.at);
    const off = below.map((at) => at - seam.at).sort((a, b) => Math.abs(a) - Math.abs(b))[0] ?? 0;
    if (!off || Math.abs(off) > NEAR) continue;
    const moved = [
      ...seam.before.map((index) => ({ index, box: { ...boxes[index]!, w: boxes[index]!.w + off } })),
      ...seam.after.map((index) => ({ index, box: { ...boxes[index]!, x: boxes[index]!.x + off, w: boxes[index]!.w - off } })),
    ];
    if (!moved.every(({ index, box }) => fits(index, box))) continue;
    for (const { index, box } of moved) boxes[index] = box;
    seam.at += off;
  }
  return boxes;
}

/** 一排里的竖缝。上下接着、本来就对齐的两条算一条：要挪一起挪 */
function seamsOf(boxes: readonly Box[], width: number, gap: number): Seam[] {
  const seams: Seam[] = [];
  for (const at of new Set(boxes.flatMap((one) => [one.x, one.x + one.w + gap]))) {
    if (at <= 0 || at >= width + gap) continue;
    const sides = boxes.map((box, index) => ({ box, index })).filter(({ box }) => box.x === at || box.x + box.w + gap === at);
    let seam: Seam | null = null;
    for (const { box, index } of sides.sort((a, b) => a.box.y - b.box.y)) {
      if (!seam || box.y > seam.to + gap) seams.push((seam = { at, from: box.y, to: box.y, before: [], after: [] }));
      seam.to = Math.max(seam.to, box.y + box.h);
      (box.x === at ? seam.after : seam.before).push(index);
    }
  }
  return seams;
}
