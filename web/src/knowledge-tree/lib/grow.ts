// 把整个知识库排成一棵树：挑一种画法（plan.ts），茎和名字往右排好（arrange.ts），再接上枝干、土里的点和每一根线的骨架。
// 只管每样东西摆在哪，什么颜色、多粗另说；只有计算，不碰页面。
import { clamp, mix, pointOn, POINTS } from '../../strands';
import type { KnowledgeTree, River } from '../../bridge';
import { arrange, floorAt, type Ground, type Measure, type Squeeze, type Stem, type StemLeaf, type TrunkName } from './arrange';
import { aroundOf, type Around } from './corners';
import { hash, seeded } from './seeded';
import { grainsFor, NO_HEAP, planOf, type Plan, type PlanLine } from './plan';
import { soilOf, type Soil, type SoilDot } from './soil';

export interface Size {
  width: number;
  height: number;
}

/** 树底下那块石头（提问的框）：根从它肩上淌下去 */
export interface Stone {
  half: number;
  top: number;
  height: number;
}

export interface GrownStrand extends PlanLine {
  /** 长在哪片叶子、哪根茎上 */
  stem: string;
  leaf: string;
  /** 它归谁：换页时照它接 */
  kin: readonly string[];
  /** POINTS 个点摊平 */
  path: Float64Array;
  /** 从土里哪个点长出来；从树干起的没有 */
  dot: string | null;
}

export interface Grown extends Size {
  plan: Plan;
  ground: number;
  cx: number;
  stone: Stone;
  nameSize: number;
  trunkSize: number;
  stems: Stem[];
  trunkNames: TrunkName[];
  strands: GrownStrand[];
  soil: Soil;
  /** 四周的说明放得下几样 */
  around: Around;
}

export type Point = [number, number];

/** 点 from 处沿 along 前进时往右手边挪 by */
const aside = ([x, y]: Point, [dx, dy]: Point, by: number): Point => {
  const long = Math.hypot(dx, dy) || 1;
  return [x + (-dy / long) * by, y + (dx / long) * by];
};
/** 横着不许走过头：夹在两头之间，免得线拐回来 */
const hold = ([x, y]: Point, a: number, b: number): Point => [clamp(x, Math.min(a, b), Math.max(a, b)), y];

const mean = (values: readonly number[]) => values.reduce((sum, v) => sum + v, 0) / Math.max(1, values.length);

/** 树离两边至少多远 */
const PAD = 34;

/** 窗口多大，地面、字号、石头就照它定。石头是底下那个框站的地方，根从它两边淌下去；next：小树苗那页站的是写着下一步的框，大一点 */
export function frameOf({ width, height }: Size, next = false) {
  const scale = clamp(height / 900, 0.92, 1.5);
  const ground = height - 176 * Math.min(1.3, scale);
  const nameSize = Math.min(14, Math.max(12.5, 9.6 * scale));
  const trunkSize = Math.min(30, 20.5 * scale);
  const stone = next
    ? { half: Math.min(218 * Math.min(1.1, scale), width * 0.3), top: ground + 22, height: 52 }
    : { half: Math.min(170, width * 0.3), top: ground + 26, height: 44 };
  return { scale, ground, nameSize, trunkSize, stone };
}

/** 一根线在一组线里排第几（正中是 0），这组一共几根 */
interface Rank {
  at: number;
  of: number;
}

function ranked<T>(items: readonly T[], group: (item: T) => string): Rank[] {
  const by = new Map<string, number[]>();
  items.forEach((item, i) => by.set(group(item), [...(by.get(group(item)) ?? []), i]));
  const out: Rank[] = new Array<Rank>(items.length);
  for (const members of by.values()) members.forEach((i, n) => (out[i] = { at: n - (members.length - 1) / 2, of: members.length }));
  return out;
}

interface Loose {
  stem: Stem;
  leaf: StemLeaf;
  line: PlanLine;
}

/** 线从左到右的先后：主干、分支、茎照排好的；一根茎里左边叶子的线在左、右边的在右 */
const inOrder = (stems: readonly Stem[]): Loose[] =>
  stems.flatMap((stem) => {
    const left = stem.leaves.filter((leaf) => leaf.side < 0);
    const right = stem.leaves.filter((leaf) => leaf.side > 0).reverse();
    return [...left, ...right].flatMap((leaf) => leaf.lines.map((line) => ({ stem, leaf, line })));
  });

/** 每根线落到土里哪个点：同一组里从左到右匀着分，绿线找绿点。bare 是小树苗：绿的是拆过的，别的线从空心的点里出来 */
function seatsOf(lines: readonly PlanLine[], soil: Soil, bare: boolean): (SoilDot | null)[] {
  const out: (SoilDot | null)[] = lines.map(() => null);
  const groups = new Map<string, number[]>();
  lines.forEach((line, i) => {
    if (line.heap === NO_HEAP) return;
    const key = `${line.heap}|${line.fresh}`;
    groups.set(key, [...(groups.get(key) ?? []), i]);
  });
  for (const members of groups.values()) {
    const { heap, fresh } = lines[members[0]!]!;
    const used = soil.dots.filter((dot) => dot.heap === heap && dot.used === (fresh || !bare));
    const same = used.filter((dot) => dot.fresh === fresh);
    const seats = [...(same.length ? same : used)].sort((a, b) => a.x - b.x || a.y - b.y);
    if (seats.length) members.forEach((i, n) => (out[i] = seats[Math.floor((n * seats.length) / members.length)]!));
  }
  return out;
}

interface Bough {
  fork: Point;
  mid: Point;
  join: number;
  /** 这根主干的线合起来多宽、几根 */
  wide: number;
  count: number;
  twigs: Map<number, Point>;
}

interface Frame {
  cx: number;
  width: number;
  ground: number;
  scale: number;
  trunkHeight: number;
  /** 树干里一根线和下一根隔多远 */
  step: number;
  /** 有主干的名字写在自己那一枝顶上：枝干先竖直往下，过了最矮的茎站的那条线再往中间拐，不从旁边的名字上穿过去 */
  upright: boolean;
}

/**
 * 从叉开的地方到拢成一束，中间两个拐点各在哪：mid、tip 是高度走到几成，out 是横着走到几成。
 * 枝干竖直下来再拐的（upright），最后一段多往下走一点，弯才圆
 */
const BEND = { slant: { mid: 0.6, out: 0.74, tip: 0.62 }, upright: { mid: 0.46, out: 0.86, tip: 0.44 } };

/** 一根主干分出去的地方：在哪叉开、往哪拐、到哪拢成一束 */
function boughOf(stems: readonly Stem[], all: readonly number[], frame: Frame): Bough {
  const { cx, width, ground, scale, trunkHeight, step } = frame;
  const x = mean(stems.map((stem) => stem.x));
  const k = clamp((x - cx) / (width / 2), -1, 1);
  const lowest = Math.max(...stems.map((stem) => stem.y), frame.upright ? floorAt(x, frame, width) : 0);
  const join = lowest + 16 * scale;
  const inTrunk = mean(all) * step;
  // 叉在哪一高度：中间的高一点，但得留够拐弯的地方，不然线挤成一个台阶
  const low = Math.min(ground - trunkHeight * 0.6, join + 142 * scale);
  const fork: Point = [cx + inTrunk + k * 10, Math.max(ground - trunkHeight * (0.7 + 0.62 * (1 - Math.abs(k))), low)];
  const bend = frame.upright ? BEND.upright : BEND.slant;
  const mid: Point = [mix(cx + inTrunk, x, 0.7), mix(fork[1], join, bend.mid)];
  const twigs = new Map<number, Point>();
  for (const branch of new Set(stems.map((stem) => stem.branch))) {
    const at = mean(stems.filter((stem) => stem.branch === branch).map((stem) => stem.x));
    twigs.set(branch, [mix(mid[0], at, bend.out), mix(mid[1], join, bend.tip)]);
  }
  const count = all.length;
  return { fork, mid, join, wide: Math.min(0.8 * count, 5 * Math.sqrt(count)), count, twigs };
}

interface Way {
  loose: Loose;
  bough: Bough;
  /** 在这根主干、这个分支、这根茎里各排第几 */
  inBough: Rank;
  inBranch: Rank;
  inStem: Rank;
  jitter: number;
}

/** 根：从土里那个点长上来，从石头肩上淌过去，拢进树干。前八个骨架点；whole 是在树干里排第几 */
function rootOf(seat: SoilDot | null, lay: number, whole: Rank, frame: Frame, stone: Stone, soilTop: number): Point[] {
  const { cx, ground, scale, trunkHeight, step } = frame;
  const trunk: Point = [cx + whole.at * step * 1.06, ground - trunkHeight * 0.42];
  // 一条收藏都不剩的主题：从树干脚下起
  if (!seat) return [...Array.from({ length: 7 }, (_, i): Point => [trunk[0], mix(ground, trunk[1], i / 7)]), trunk];
  const { x, y, side } = seat;
  const edge = cx + side * (stone.half + 8);
  const up = lay * 38 * Math.min(1.2, scale);
  return [
    [x, y],
    [x, soilTop - 10],
    [x - side * 5, soilTop - 26],
    [mix(edge, x, 0.62), mix(stone.top + 20, stone.top - 12, lay)],
    [mix(cx, edge, 0.9), stone.top - 3 - up],
    [mix(cx, edge, 0.46) + whole.at * step * 0.4, stone.top - 9 - up * 0.92],
    [mix(cx, edge, 0.13) + whole.at * step * 1.15, stone.top - 26 - up * 0.7],
    trunk,
  ];
}

/** 骨架点摊平成一根线 */
export function flat(points: readonly Point[]): Float64Array {
  const path = new Float64Array(POINTS * 2);
  points.forEach(([x, y], i) => {
    path[i * 2] = x;
    path[i * 2 + 1] = y;
  });
  return path;
}

/** 一根线的十八个骨架点：根那八个，再过主干、分支，长到叶子 */
function pathOf(root: readonly Point[], { loose, bough, inBough, inBranch, inStem, jitter }: Way, step: number) {
  const { stem, leaf } = loose;
  const { fork, mid, join } = bough;
  const tip = bough.twigs.get(stem.branch)!;
  const inside = bough.wide / Math.max(1, bough.count);
  const between = stem.thick / Math.max(3, inStem.of);
  const thin = Math.min(0.8, 30 / Math.sqrt(inBranch.of) / 5);
  const top = stem.x + inStem.at * between;
  const y0 = join + 6;
  const y1 = Math.min(join - 10, stem.y + 12);
  return flat([
    ...root,
    [fork[0] + inBough.at * step, fork[1]],
    aside([mix(fork[0], mid[0], 0.52), mix(fork[1], mid[1], 0.56)], [mid[0] - fork[0], mid[1] - fork[1]], inBough.at * mix(step, inside, 0.6)),
    hold(aside(mid, [tip[0] - fork[0], tip[1] - fork[1]], inBough.at * inside + jitter), fork[0], top),
    hold(aside(tip, [stem.x - mid[0], join - mid[1]], inBranch.at * thin + jitter), mid[0], top),
    [top, y0],
    [top, mix(y0, y1, 0.34)],
    [top, mix(y0, y1, 0.67)],
    [top, y1],
    [stem.x + inStem.at * between * 0.7, stem.y],
    [stem.x, stem.y - leaf.up],
  ]);
}

/** 站成一排的主干名字底下有线穿过去吗：有就回这一排该抬到多高 */
function clearLine(strands: readonly GrownStrand[], names: readonly TrunkName[], nameLine: number, trunkSize: number): number {
  let need = nameLine;
  const wide = trunkSize * 0.56 + 4;
  for (const name of names) {
    if (name.lift !== undefined) continue;
    for (const { path } of strands) {
      for (let i = 7; i < 14; i++) {
        const [a, b, c, d] = [path[i * 2 - 2]!, path[i * 2]!, path[i * 2 + 2]!, path[i * 2 + 4]!];
        if (Math.max(a, b, c, d) < name.x - wide || Math.min(a, b, c, d) > name.x + wide) continue;
        for (let q = 0; q < 8; q++) {
          const [x, y] = pointOn(path, i, q / 8);
          if (Math.abs(x - name.x) < wide && y > name.top && y < need + 9) need = y - 9;
        }
      }
    }
  }
  return need;
}

/** 树干以下：土里的点，和每一根线的根。lines 照从左到右排好；per 是一根线代表几条收藏，heaps 是土里那几组，bare 是小树苗 */
export function rooted(lines: readonly PlanLine[], per: number, heaps: River['heaps'], box: Size, bare = false) {
  const { scale, ground, stone } = frameOf(box, bare);
  const cx = box.width / 2;
  const trunkWidth = Math.min(box.width * 0.24, (56 + 4.5 * Math.sqrt(lines.length)) * Math.min(1.25, scale));
  const frame: Frame = {
    cx, width: box.width, ground, scale, trunkHeight: 122 * scale, step: trunkWidth / Math.max(1, lines.length), upright: false,
  };
  const soilTop = ground + 72 * Math.min(1.2, scale);
  const reach = cx - PAD - 18;
  const grown = heaps.map((_heap, i) => {
    const own = lines.filter((line) => line.heap === i);
    const fresh = own.filter((line) => line.fresh).length;
    return { lines: bare ? fresh : own.length, fresh };
  });
  const soil = soilOf({
    heaps, grown, per, center: cx, near: stone.half + 40, far: reach, top: soilTop, rows: Math.max(4, Math.floor((box.height - 62 - soilTop) / 5)),
  });

  const seats = seatsOf(lines, soil, bare);
  // 同一边里远的叠在上面
  const lays = lines.map(() => 0.5);
  for (const side of [-1, 1]) {
    const mine = seats.flatMap((seat, i) => (seat?.side === side ? [{ i, far: Math.abs(seat.x - cx) }] : [])).sort((a, b) => a.far - b.far);
    mine.forEach(({ i }, n) => (lays[i] = n / Math.max(1, mine.length - 1)));
  }
  const whole = ranked(lines, () => '');
  const roots = lines.map((_line, i) => rootOf(seats[i]!, lays[i]!, whole[i]!, frame, stone, soilTop));
  return { soil, seats, whole, roots, frame };
}

/** 茎摆好以后接上别的：土里的点、根、枝干，每一根线的骨架 */
function connect(per: number, heaps: River['heaps'], box: Size, stems: Stem[]): Pick<Grown, 'soil' | 'strands'> {
  const lines = inOrder(stems);
  const { soil, seats, whole, roots, frame: straight } = rooted(lines.map(({ line }) => line), per, heaps, box);
  const frame: Frame = { ...straight, upright: stems.some((stem) => stem.bare) };
  const inBough = ranked(lines, ({ stem }) => String(stem.trunk));
  const inBranch = ranked(lines, ({ stem }) => `${stem.trunk}/${stem.branch}`);
  const inStem = ranked(lines, ({ stem }) => stem.key);
  const boughs = new Map<number, Bough>();
  for (const trunk of new Set(stems.map((stem) => stem.trunk))) {
    const mine = lines.flatMap(({ stem }, i) => (stem.trunk === trunk ? [whole[i]!.at] : []));
    boughs.set(trunk, boughOf(stems.filter((stem) => stem.trunk === trunk), mine, frame));
  }
  const strands = lines.map((loose, i): GrownStrand => {
    const { stem, leaf, line } = loose;
    const jitter = seeded(hash(line.key))() - 0.5;
    const way: Way = { loose, bough: boughs.get(stem.trunk)!, inBough: inBough[i]!, inBranch: inBranch[i]!, inStem: inStem[i]!, jitter };
    return { ...line, stem: stem.key, leaf: leaf.key, kin: leaf.kin, dot: seats[i]?.key ?? null, path: pathOf(roots[i]!, way, frame.step) };
  });
  return { soil, strands };
}

/** 照这一种画法排；这个窗口里摆不下回 needs（要多宽）。squeeze 是只写哪几个名字、别的缩多少 */
export function lay(
  plan: Plan, tree: KnowledgeTree, box: Size, measure: Measure, lift: number, pass: number, bare: boolean, squeeze: Squeeze = {},
): Grown | { needs: number } {
  const { scale, ground, nameSize, trunkSize, stone } = frameOf(box);
  const nameLine = ground - 226 * scale + 8 - lift;
  // 窗口窄时四周的说明收起来了（knowledgeTree.css），不给它们留地方
  const corners = bare ? null : { left: { width: 400, height: 236 }, right: { width: 190, height: 222 } };
  const land: Ground = { ground, scale, pad: PAD, nameSize, trunkSize, nameLine, corners };
  const placed = arrange(plan, box, land, measure, squeeze);
  if ('needs' in placed) return placed;
  const { stems, trunkNames } = placed;
  const cx = box.width / 2;
  const { soil, strands } = connect(plan.per, tree.river.heaps, box, stems);

  const need = clearLine(strands, trunkNames, nameLine, trunkSize);
  if (need < nameLine - 0.5 && pass < 6) {
    const again = lay(plan, tree, box, measure, lift + (nameLine - need), pass + 1, bare, squeeze);
    if (!('needs' in again)) return again;
  }
  const around = aroundOf(stems, trunkNames, { width: box.width, nameSize, trunkSize });
  return { plan, width: box.width, height: box.height, ground, cx, stone, nameSize, trunkSize, stems, trunkNames, strands, soil, around };
}

/** 树最矮多高：再矮，叶子和名字就顶出画布了。窗口比它矮，页面上下滚 */
const LOWEST = 600;
/** 窗口窄到这个数，四周的说明收起 */
const NARROW = 760;

/** 窗口这么大时画布多大 */
export const boxOf = (shown: Size, lowest = LOWEST): Size => ({ width: shown.width, height: Math.max(shown.height, lowest) });

/** 窗口这么大时石头在窗口的哪儿：离底边和树上留的那个空当一样高（窗口比画布矮时框一直看得见，不跟着滚） */
export function stoneOf(shown: Size, lowest = LOWEST, next = false): { cx: number; stone: Stone } {
  const box = boxOf(shown, lowest);
  const { stone } = frameOf(box, next);
  return { cx: shown.width / 2, stone: { ...stone, top: stone.top - (box.height - shown.height) } };
}

/** 整棵树。从细到粗挑头一种摆得下的画法；最粗的也摆不下就放宽画布，页面左右滚 */
export function growTree(tree: KnowledgeTree, shown: Size, measure: Measure, since: string): Grown {
  const box = boxOf(shown);
  const bare = shown.width <= NARROW;
  let widest = box.width;
  let last: Plan | null = null;
  for (const grain of grainsFor(tree)) {
    last = planOf(tree, grain, since);
    const out = lay(last, tree, box, measure, 0, 0, bare);
    if (!('needs' in out)) return out;
    widest = out.needs;
  }
  for (let width = Math.ceil(widest); ; width = Math.ceil(width * 1.15)) {
    const out = lay(last!, tree, { width, height: box.height }, measure, 0, 0, bare);
    if (!('needs' in out)) return out;
  }
}
