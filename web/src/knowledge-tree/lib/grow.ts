// 把整个知识库排成一棵树：挑一种画法（plan.ts），茎和名字往右排好（arrange.ts），再接上枝干、土里的点和每一根线的骨架。
// 只管每样东西摆在哪，什么颜色、多粗另说；只有计算，不碰页面。
import { clamp, mix, pointOn, POINTS } from '../../strands';
import type { KnowledgeTree } from '../../bridge';
import { arrange, type Ground, type Measure, type Squeeze, type Stem, type StemLeaf, type TrunkName } from './arrange';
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

type Point = [number, number];

/** 点 from 处沿 along 前进时往右手边挪 by */
const aside = ([x, y]: Point, [dx, dy]: Point, by: number): Point => {
  const long = Math.hypot(dx, dy) || 1;
  return [x + (-dy / long) * by, y + (dx / long) * by];
};
/** 横着不许走过头：夹在两头之间，免得线拐回来 */
const hold = ([x, y]: Point, a: number, b: number): Point => [clamp(x, Math.min(a, b), Math.max(a, b)), y];

const mean = (values: readonly number[]) => values.reduce((sum, v) => sum + v, 0) / Math.max(1, values.length);

/** 窗口多大，地面、字号、石头就照它定 */
function frameOf({ width, height }: Size) {
  const scale = clamp(height / 900, 0.92, 1.5);
  const ground = height - 176 * Math.min(1.3, scale);
  const nameSize = Math.min(14, Math.max(12.5, 9.6 * scale));
  const trunkSize = Math.min(30, 20.5 * scale);
  const stone = { half: Math.min(218 * Math.min(1.1, scale), width * 0.3), top: ground + 22, height: 52 };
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

/** 每根线落到土里哪个点：同一组里从左到右匀着分，绿线找绿点 */
function seatsOf(lines: readonly Loose[], soil: Soil): (SoilDot | null)[] {
  const out: (SoilDot | null)[] = lines.map(() => null);
  const groups = new Map<string, number[]>();
  lines.forEach(({ line }, i) => {
    if (line.heap === NO_HEAP) return;
    const key = `${line.heap}|${line.fresh}`;
    groups.set(key, [...(groups.get(key) ?? []), i]);
  });
  for (const members of groups.values()) {
    const { heap, fresh } = lines[members[0]!]!.line;
    const used = soil.dots.filter((dot) => dot.heap === heap && dot.used);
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
}

/** 一根主干分出去的地方：在哪叉开、往哪拐、到哪拢成一束 */
function boughOf(stems: readonly Stem[], all: readonly number[], { cx, width, ground, scale, trunkHeight, step }: Frame): Bough {
  const x = mean(stems.map((stem) => stem.x));
  const k = clamp((x - cx) / (width / 2), -1, 1);
  const join = Math.max(...stems.map((stem) => stem.y)) + 16 * scale;
  const inTrunk = mean(all) * step;
  // 叉在哪一高度：中间的高一点，但得留够拐弯的地方，不然线挤成一个台阶
  const low = Math.min(ground - trunkHeight * 0.6, join + 142 * scale);
  const fork: Point = [cx + inTrunk + k * 10, Math.max(ground - trunkHeight * (0.7 + 0.62 * (1 - Math.abs(k))), low)];
  const mid: Point = [mix(cx + inTrunk, x, 0.7), mix(fork[1], join, 0.6)];
  const twigs = new Map<number, Point>();
  for (const branch of new Set(stems.map((stem) => stem.branch))) {
    const at = mean(stems.filter((stem) => stem.branch === branch).map((stem) => stem.x));
    twigs.set(branch, [mix(mid[0], at, 0.74), mix(mid[1], join, 0.62)]);
  }
  const count = all.length;
  return { fork, mid, join, wide: Math.min(0.8 * count, 5 * Math.sqrt(count)), count, twigs };
}

interface Way {
  loose: Loose;
  seat: SoilDot | null;
  bough: Bough;
  /** 在整棵树、这根主干、这个分支、这根茎里各排第几 */
  whole: Rank;
  inBough: Rank;
  inBranch: Rank;
  inStem: Rank;
  /** 同一边里离正中多远（0 到 1）：远的叠在上面 */
  lay: number;
  jitter: number;
}

/** 一根线的十八个骨架点：从土里它那个点长上来，过树干、主干、分支，长到叶子 */
function pathOf({ loose, seat, bough, whole, inBough, inBranch, inStem, lay, jitter }: Way, frame: Frame, stone: Stone, soilTop: number) {
  const { stem, leaf } = loose;
  const { cx, ground, scale, trunkHeight, step } = frame;
  const { fork, mid, join } = bough;
  const tip = bough.twigs.get(stem.branch)!;
  const inside = bough.wide / Math.max(1, bough.count);
  const between = stem.thick / Math.max(3, inStem.of);
  const thin = Math.min(0.8, 30 / Math.sqrt(inBranch.of) / 5);
  const top = stem.x + inStem.at * between;
  const y0 = join + 6;
  const y1 = Math.min(join - 10, stem.y + 12);
  const trunk: Point = [cx + whole.at * step * 1.06, ground - trunkHeight * 0.42];
  let root: Point[];
  if (seat) {
    const { x, y, side } = seat;
    const edge = cx + side * (stone.half + 8);
    const up = lay * 38 * Math.min(1.2, scale);
    root = [
      [x, y],
      [x, soilTop - 10],
      [x - side * 5, soilTop - 26],
      [mix(edge, x, 0.62), mix(stone.top + 20, stone.top - 12, lay)],
      [mix(cx, edge, 0.9), stone.top - 3 - up],
      [mix(cx, edge, 0.46) + whole.at * step * 0.4, stone.top - 9 - up * 0.92],
      [mix(cx, edge, 0.13) + whole.at * step * 1.15, stone.top - 26 - up * 0.7],
    ];
  } else {
    // 一条收藏都不剩的主题：从树干脚下起
    root = Array.from({ length: 7 }, (_, i): Point => [trunk[0], mix(ground, trunk[1], i / 7)]);
  }
  const points: Point[] = [
    ...root,
    trunk,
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
  ];
  const path = new Float64Array(POINTS * 2);
  points.forEach(([x, y], i) => {
    path[i * 2] = x;
    path[i * 2 + 1] = y;
  });
  return path;
}

/** 主干的名字底下有线穿过去吗：有就回名字该抬到多高 */
function clearLine(strands: readonly GrownStrand[], names: readonly TrunkName[], nameLine: number, trunkSize: number): number {
  let need = nameLine;
  const wide = trunkSize * 0.56 + 4;
  for (const name of names) {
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

/** 照这一种画法排；这个窗口里摆不下回 needs（要多宽）。squeeze 是只写哪几个名字、别的缩多少 */
export function lay(
  plan: Plan, tree: KnowledgeTree, box: Size, measure: Measure, lift: number, pass: number, bare: boolean, squeeze: Squeeze = {},
): Grown | { needs: number } {
  const { scale, ground, nameSize, trunkSize, stone } = frameOf(box);
  const nameLine = ground - 226 * scale + 8 - lift;
  // 窗口窄时四周的说明收起来了（knowledgeTree.css），不给它们留地方
  const corners = bare ? null : { left: { width: 400, height: 236 }, right: { width: 190, height: 222 } };
  const land: Ground = { ground, scale, pad: 34, nameSize, trunkSize, nameLine, corners };
  const placed = arrange(plan, box, land, measure, squeeze);
  if ('needs' in placed) return placed;
  const { stems, trunkNames } = placed;
  const cx = box.width / 2;
  const lines = inOrder(stems);
  const whole = ranked(lines, () => '');
  const inBough = ranked(lines, ({ stem }) => String(stem.trunk));
  const inBranch = ranked(lines, ({ stem }) => `${stem.trunk}/${stem.branch}`);
  const inStem = ranked(lines, ({ stem }) => stem.key);

  const trunkWidth = Math.min(box.width * 0.24, (56 + 4.5 * Math.sqrt(lines.length)) * Math.min(1.25, scale));
  const frame: Frame = { cx, width: box.width, ground, scale, trunkHeight: 122 * scale, step: trunkWidth / Math.max(1, lines.length) };
  const boughs = new Map<number, Bough>();
  for (const trunk of new Set(stems.map((stem) => stem.trunk))) {
    const mine = lines.flatMap(({ stem }, i) => (stem.trunk === trunk ? [whole[i]!.at] : []));
    boughs.set(trunk, boughOf(stems.filter((stem) => stem.trunk === trunk), mine, frame));
  }

  const soilTop = ground + 72 * Math.min(1.2, scale);
  const reach = cx - land.pad - 18;
  const heaps = tree.river.heaps;
  const grown = heaps.map((_heap, i) => {
    const own = lines.filter(({ line }) => line.heap === i);
    return { lines: own.length, fresh: own.filter(({ line }) => line.fresh).length };
  });
  const soil = soilOf({
    heaps, grown, per: plan.per, center: cx, near: stone.half + 40, far: reach, top: soilTop, rows: Math.max(4, Math.floor((box.height - 62 - soilTop) / 5)),
  });

  const seats = seatsOf(lines, soil);
  // 同一边里远的叠在上面
  const lays = lines.map(() => 0.5);
  for (const side of [-1, 1]) {
    const mine = seats.flatMap((seat, i) => (seat?.side === side ? [{ i, far: Math.abs(seat.x - cx) }] : [])).sort((a, b) => a.far - b.far);
    mine.forEach(({ i }, n) => (lays[i] = n / Math.max(1, mine.length - 1)));
  }

  const strands = lines.map((loose, i): GrownStrand => {
    const { stem, leaf, line } = loose;
    const way: Way = {
      loose, seat: seats[i]!, bough: boughs.get(stem.trunk)!, lay: lays[i]!, jitter: seeded(hash(line.key))() - 0.5,
      whole: whole[i]!, inBough: inBough[i]!, inBranch: inBranch[i]!, inStem: inStem[i]!,
    };
    return { ...line, stem: stem.key, leaf: leaf.key, kin: leaf.kin, dot: seats[i]?.key ?? null, path: pathOf(way, frame, stone, soilTop) };
  });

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
export const boxOf = (shown: Size): Size => ({ width: shown.width, height: Math.max(shown.height, LOWEST) });

/** 窗口这么大时底下那个框在窗口的哪儿：离底边和树上留的那个空当一样高（窗口比画布矮时框一直看得见，不跟着滚） */
export function stoneOf(shown: Size): { cx: number; stone: Stone } {
  const box = boxOf(shown);
  const { stone } = frameOf(box);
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
