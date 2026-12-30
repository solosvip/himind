// 还一个主题都没有时的那棵小树苗：土里是整个收藏，每一条都牵出一根线，拢成树干，再分到几片还空着的叶子里，成了它们的叶脉。
// 树苗长什么样是手画的（LEAVES）；土里的点和根，和长大以后那棵树用的是同一套（grow.ts 的 rooted）。只有计算，不碰页面。
import { clamp, mix } from '../../strands';
import type { River } from '../../bridge';
import { boxOf, flat, frameOf, rooted, type Grown, type Point, type Size, type Stone } from './grow';
import { linesFor, NO_HEAP, scaleFor, type PlanLine } from './plan';

export interface SaplingLeaf {
  key: string;
  x: number;
  y: number;
  radius: number;
  turn: number;
}

/** fresh 是已经拆过的，画成绿的 */
export interface SaplingLine extends PlanLine {
  path: Float64Array;
  /** 长上来时慢多少（0 到 1）：一股里正中的先到、两边的跟着，前头是一个毛茸茸的尖，不是齐刷刷一刀 */
  late: number;
}

export interface Sapling extends Size, Pick<Grown, 'soil'> {
  cx: number;
  stone: Stone;
  /** 一个点、一根线代表几条收藏 */
  per: number;
  leaves: SaplingLeaf[];
  lines: SaplingLine[];
}

/**
 * 七片叶子，从左到右：最外面的线分给最低的那片，树干越往上越细，线不打叉。
 * off 是线在茎上多高处分出去，x、y 是叶柄接着叶子的地方（横着是离茎多远，竖着是多高，都是树苗大小的几成），turn 是歪多少度
 */
const LEAVES = [
  { off: 0.12, x: -0.94, y: 0.44, radius: 0.88, turn: -42 },
  { off: 0.36, x: -0.72, y: 0.69, radius: 1, turn: -30 },
  { off: 0.6, x: -0.34, y: 0.89, radius: 0.84, turn: -16 },
  { off: 0.76, x: 0.1, y: 0.98, radius: 1.08, turn: 6 },
  { off: 0.5, x: 0.58, y: 0.81, radius: 0.94, turn: 24 },
  { off: 0.26, x: 0.92, y: 0.58, radius: 1, turn: 36 },
  { off: 0.05, x: 0.98, y: 0.3, radius: 0.8, turn: 50 },
] as const;

/** 一条都没收过时，一片叶子画几根线（从框后面长出来） */
const BARE = 9;

/** 左上角那几句占到哪（说明两行、底下三步）：叶子不碰它们 */
const INTRO = [{ right: 376, bottom: 60 }, { right: 296, bottom: 172 }] as const;
/** 窗口窄到这么宽，那几句往下让这么多，顶上留给后台没开时的那一行（firstTree.css） */
const NARROW = { width: 760, down: 18 };

const smooth = (t: number) => t * t * (3 - 2 * t);

/** 叶子（strands 的 leafPath，半径算 1）从叶柄往上，歪多少度的地方有多长：正中是缺口，两边最长 */
const RIM: readonly (readonly [turn: number, long: number])[] = [[0, 0.74], [4, 0.94], [10, 1.05], [24, 1.09], [50, 1.13], [58, 1.08]];

/** 一根叶脉的两个骨架点：side 从最左 -1 到最右 1；离叶子的边留一点，不出去 */
function vein(side: number): [Point, Point] {
  const far = Math.abs(side);
  const turn = far * 57;
  const i = Math.max(1, RIM.findIndex(([at]) => at >= turn));
  const [[from, short], [to, long]] = [RIM[i - 1]!, RIM[i]!];
  const reach = 0.88 * mix(short, long, (turn - from) / (to - from));
  const [x, y] = [Math.sign(side) * Math.sin((turn * Math.PI) / 180) * reach, -Math.cos((turn * Math.PI) / 180) * reach];
  return [[x * mix(0.46, 0.33, far * far), y * mix(0.55, 0.9, far * far)], [x, y]];
}

/** 土里一个点都没有：树干往下接到框后面，脚下张开一点，不是悬在框上面平着切一刀 */
const fromStone = (root: readonly Point[], cx: number, { top }: Stone): Point[] => {
  const [x, y] = root.at(-1)!;
  return root.map((_, i): Point => {
    const up = i / (root.length - 1);
    return [cx + (x - cx) * mix(1.5, 1, smooth(Math.min(1, up * 1.4))), mix(top + 20, y, up)];
  });
};

/** 树苗这一页最矮能画多高：它比长大的树矮得起，矮窗口里整幅一屏看完，再矮才上下滚 */
export const SAPLING_LOWEST = 500;
/** 再矮就不像一棵树了 */
const SHORTEST = 110;

/** 有没有哪片叶子伸进了左上角那几句：叶子当一个圆，圆心在叶柄往上半片多一点 */
function touches(leaves: readonly SaplingLeaf[], down: number): boolean {
  return leaves.some(({ x, y, radius, turn }) => {
    const angle = (turn * Math.PI) / 180;
    const [left, top] = [x + Math.sin(angle) * radius * 0.6 - radius * 0.95, y - Math.cos(angle) * radius * 0.6 - radius * 0.6];
    return INTRO.some((block) => left < block.right && top < block.bottom + down);
  });
}

export function saplingOf(shown: Size, heaps: River['heaps']): Sapling {
  const box = boxOf(shown, SAPLING_LOWEST);
  const { ground, scale, stone } = frameOf(box, true);
  const cx = box.width / 2;
  const per = scaleFor(heaps.map((heap) => heap.items));
  const picked = heaps.flatMap(({ items, loose }, heap) => {
    const split = linesFor(items - loose, per);
    return Array.from({ length: linesFor(items, per) }, (_, i) => ({ heap, fresh: i < split }));
  });
  const given = picked.length ? picked : Array.from({ length: LEAVES.length * BARE }, () => ({ heap: NO_HEAP, fresh: false }));
  // 轮着分给每一片：一片叶子里老的新的都有
  const lines = LEAVES.flatMap((_leaf, at) =>
    given.filter((_line, i) => i % LEAVES.length === at).map((line, i): PlanLine & { leaf: number } => ({ ...line, key: `sapling:${at}|${i}`, leaf: at })),
  );
  const { soil, whole, roots, frame } = rooted(lines, per, heaps, box, true);

  const foot = ground - frame.trunkHeight * 0.42;
  const sized = (top: number) => {
    const big = 34 * Math.min(1.2, scale);
    const tall = foot - (top + big);
    const wide = Math.min(168 * scale, tall * 0.42);
    const leaves = LEAVES.map((leaf, i): SaplingLeaf => ({
      key: `sapling:${i}`, x: cx + leaf.x * wide, y: foot - leaf.y * tall, radius: Math.min(big, wide * 0.22) * leaf.radius, turn: leaf.turn,
    }));
    return { top, tall, leaves };
  };
  // 能长多高长多高：碰到左上角那几句就矮一点再试
  const down = shown.width <= NARROW.width ? NARROW.down : 0;
  let { top, tall, leaves } = sized(84 * scale);
  while (touches(leaves, down) && foot - top > SHORTEST) ({ top, tall, leaves } = sized(top + 6));
  // 茎微微往右摆一下，不是一根直棍
  const stemX = (h: number) => cx + Math.sin(h * Math.PI * 1.15) * 7 * scale;
  const narrow = (h: number) => mix(1, 0.3, smooth(clamp(h / 0.8, 0, 1)));

  const strands = lines.map((line, i): SaplingLine => {
    const shape = LEAVES[line.leaf]!;
    const leaf = leaves[line.leaf]!;
    const mates = lines.flatMap((one, k) => (one.leaf === line.leaf ? [whole[k]!.at] : []));
    const center = mates.reduce((sum, one) => sum + one, 0) / mates.length;
    const rank = mates.indexOf(whole[i]!.at);
    const at = (h: number, offset: number): Point => [stemX(h) + offset * frame.step * 1.06 * narrow(h), foot - h * tall];
    const angle = (leaf.turn * Math.PI) / 180;
    const along: Point = [Math.sin(angle), -Math.cos(angle)];
    const from = at(shape.off, center);
    const long = Math.hypot(leaf.x - from[0], leaf.y - from[1]);
    const [a, b, c, d] = [from, [from[0], from[1] - long * 0.42], [leaf.x - along[0] * long * 0.4, leaf.y - along[1] * long * 0.4], [leaf.x, leaf.y]] as const;
    const spread = (whole[i]!.at - center) * frame.step * 1.06 * narrow(shape.off);
    const stalk = (t: number): Point => {
      const u = 1 - t;
      const on = [0, 1].map((k) => u * u * u * a[k]! + 3 * u * u * t * b[k]! + 3 * u * t * t * c[k]! + t * t * t * d[k]!) as Point;
      const way = [0, 1].map((k) => 3 * u * u * (b[k]! - a[k]!) + 6 * u * t * (c[k]! - b[k]!) + 3 * t * t * (d[k]! - c[k]!)) as Point;
      const far = Math.hypot(...way) || 1;
      const by = spread * (1 - smooth(t));
      return [on[0] + (-way[1] / far) * by, on[1] + (way[0] / far) * by];
    };
    // 进了叶子就散成叶脉
    const side = mates.length > 1 ? (rank / (mates.length - 1)) * 2 - 1 : 0;
    const [near, end] = vein(side);
    const turned = ([x, y]: Point): Point => [
      leaf.x + (x * Math.cos(angle) - y * Math.sin(angle)) * leaf.radius,
      leaf.y + (x * Math.sin(angle) + y * Math.cos(angle)) * leaf.radius,
    ];
    const path = flat([
      ...(picked.length ? roots[i]! : fromStone(roots[i]!, cx, stone)),
      at(shape.off * 0.34, whole[i]!.at),
      at(shape.off * 0.68, whole[i]!.at),
      stalk(0.02),
      stalk(0.3),
      stalk(0.56),
      stalk(0.8),
      stalk(1),
      stalk(1),
      turned(near),
      turned(end),
    ]);
    return { key: line.key, heap: line.heap, fresh: line.fresh, path, late: 0.7 * Math.abs(side) + 0.3 * ((i * 0.618) % 1) };
  });
  return { width: box.width, height: box.height, cx, stone, per, soil, leaves, lines: strands };
}
