// 一根根茎往右排：每根挑一个高度，挑能靠得最左的那个；名字、叶子、茎谁也不碰谁。主干的大名字站在它第一根茎的左边；
// 下面一个分支都没有的主干只有一枝，大名字就写在这一枝顶上，正对着它。
// 放得下就把空当匀开，放不下就说放不下，让 grow.ts 换一种画法。只有计算，不碰页面。
import { clamp, mix } from '../../strands';
import type { Plan, PlanLeaf, PlanStem } from './plan';
import { hash, seeded } from './seeded';
import { standing, type Taken } from './standing';

export interface Box {
  width: number;
  height: number;
}

/** 量一行字多长；strong 是主干名字那种粗的 */
export type Measure = (text: string, size: number, strong: boolean) => number;

export interface StemLeaf extends PlanLeaf {
  /** 长在茎的左边还是右边 */
  side: -1 | 1;
  /** 从茎的底往上多高 */
  up: number;
  /** 歪多少度 */
  turn: number;
  radius: number;
}

export interface Stem extends Omit<PlanStem, 'leaves'> {
  leaves: StemLeaf[];
  /** 写在它上头的名字；空的是不写 */
  says: string;
  /** 名字多长（竖着写，就是多高） */
  length: number;
  /** 叶子半径、叶子那一串多高、茎多粗 */
  radius: number;
  tall: number;
  thick: number;
  /** 茎的底在哪、名字的底边在哪 */
  x: number;
  y: number;
  nameY: number;
}

export interface TrunkName {
  trunk: number;
  name: string;
  x: number;
  top: number;
  bottom: number;
  /** 写在自己那一枝顶上的：底下让出枝上那行小字多高（没写小字是 0）。没有它的，都站在同一条线上 */
  lift?: number;
  /** 上头不够高，写不下的几个字省掉 */
  cut?: boolean;
}

export interface Squeeze {
  /** 叶子缩到几成；点了名的（names 里有的）缩到几成 */
  leaf?: number;
  lead?: number;
  /** 只写这几根茎的名字（键是茎的 key，值是写什么）。不给就都写自己的 */
  names?: ReadonlyMap<string, string>;
  /** 主干的名字只留有点名的茎的那几根 */
  fewTrunks?: boolean;
}

export interface Ground {
  /** 地面在多高 */
  ground: number;
  /** 照窗口高矮放大缩小 */
  scale: number;
  /** 两边留多少 */
  pad: number;
  nameSize: number;
  trunkSize: number;
  /** 主干的名字，底边站在这条线上 */
  nameLine: number;
  /** 左上角、右上角各让出一块写字，名字顶不进去；不用让的写 null */
  corners: { left: Box; right: Box } | null;
}

/** 一枝顶上写着小字时，主干的大名字再往上隔多远；离画布顶上至少多远；至少写得下几个字才写 */
const CROWN = { above: 8, edge: 6, least: 2 };
/** 一枝顶上那个大名字有多高的地方可写：小字让开以后剩下的 */
const roomAbove = (stem: Pick<Stem, 'says' | 'length' | 'nameY'>) => stem.nameY - (stem.says ? stem.length + CROWN.above : 0) - CROWN.edge;

/** 主干的名字写在它那一枝顶上：枝上写着小字的，站到小字上头。long 是这个名字全写出来多高；一点都写不下的没有 */
export function crownOf(stem: Stem, name: string, long: number, trunkSize: number): TrunkName | null {
  const lift = stem.says ? stem.length + CROWN.above : 0;
  const bottom = stem.nameY - lift;
  const tall = Math.min(long, roomAbove(stem));
  if (tall < Math.min(long, trunkSize * CROWN.least)) return null;
  return { trunk: stem.trunk, name, x: stem.x, top: bottom - tall, bottom, lift, ...(tall < long && { cut: true }) };
}

/** 枝干从哪个高度往上不再拐弯：最矮的茎站在这条线上，两边的低一点 */
export const floorAt = (x: number, { ground, scale }: { ground: number; scale: number }, width: number) =>
  ground - 226 * scale + 34 * scale * ((x - width / 2) / (width / 2)) ** 2;

/** 两样东西之间至少空这么多，再少就算放不下 */
const LEAST_GAP = 2.4;
const MOST_GAP = 60;
/** 换这么多种高矮的排法，挑最省地方的 */
const TRIES = 24;
/** 每根茎试这么多个高度，一档差这么多 */
const LEVELS = 22;
const LEVEL_STEP = 24;
/** 整根只有一枝的主干：最边上的高出几档、正中的再多几档以内随它长，再高一档就当多占这么宽（站成一排光杆，太高的一根很突兀） */
const BARE = { edge: 1.5, middle: 4.5, over: 7 };

/** 一根茎长什么样：几片叶子、多大、名字多长 */
function shapeOf(plan: PlanStem, { scale, nameSize }: Ground, measure: Measure, { leaf = 1, lead = 1, names }: Squeeze): Stem {
  const lines = plan.leaves.reduce((sum, one) => sum + one.lines.length, 0);
  const says = names ? (names.get(plan.key) ?? '') : plan.title;
  const squeeze = names && says ? lead : leaf;
  const radius = (plan.single ? Math.min(15.5, 7.6 + 2.1 * Math.sqrt(Math.max(1, lines))) : 12.6) * Math.min(1.14, scale) * squeeze;
  const step = radius * 0.6 * Math.min(1, 13 / plan.leaves.length);
  const last = plan.leaves.length - 1;
  const leaves = plan.leaves.map((one, i): StemLeaf => {
    const side = i % 2 ? 1 : -1;
    // 最顶上那片差不多朝天，越往下越躺平
    const turn = i === last ? side * 7 : side * Math.max(30, 64 - i * 6);
    return { ...one, side, up: step * (0.5 + i * 0.92), turn, radius: radius * (0.7 + 0.3 * one.size) };
  });
  const thick = plan.single ? clamp(lines * 0.5, 1.6, 4.6) : clamp(1.25 * Math.sqrt(lines), 1.6, 11);
  const length = says ? measure(says, nameSize, false) : 0;
  return { ...plan, leaves, says, length, radius, tall: leaves[last]!.up + radius + 3, thick, x: 0, y: 0, nameY: 0 };
}

export interface Arranged {
  stems: Stem[];
  trunkNames: TrunkName[];
  /** 名字和叶子之间实际空了多少 */
  gap: number;
}

export function arrange(plan: Plan, box: Box, ground: Ground, measure: Measure, squeeze: Squeeze = {}): Arranged | { needs: number } {
  const { width } = box;
  const { pad, nameSize, trunkSize, nameLine, corners } = ground;
  const side = (x: number) => (x - width / 2) / (width / 2);
  // 名字最高到哪：中间的能长高，两边的矮；角上写着字的让开
  const ceiling = (x: number) => {
    const arch = mix(74, 250, Math.abs(side(x)) ** 1.6 * (corners ? 1 : 0.6));
    const left = corners && x < corners.left.width ? corners.left.height : 0;
    const right = corners && x > width - corners.right.width ? corners.right.height : 0;
    return Math.max(arch, left, right);
  };
  const floor = (x: number) => floorAt(x, ground, width);

  const stems = plan.stems.map((stem) => shapeOf(stem, ground, measure, squeeze));
  const lively = new Set(stems.filter((stem) => stem.says).map((stem) => stem.trunk));
  const trunkLengths = new Map(plan.trunks.map(({ name }, i) => [i, measure(name, trunkSize, true)]));
  // 一根茎的三截各一半多宽：叶子、茎、竖着写的名字
  const leafHalf = (stem: Stem) => stem.radius + 1.5;
  const stalkHalf = (stem: Stem) => stem.thick / 2 + 1;
  const [nameHalf, trunkHalf] = [nameSize * 0.56, trunkSize * 0.56];
  const widest = Math.max(nameHalf, ...stems.map((stem) => Math.max(leafHalf(stem), stalkHalf(stem), stem.bare ? trunkHalf : 0)));
  const named = (trunk: number) => !squeeze.fewTrunks || lively.has(trunk);
  /** 一枝顶上写着的那一截占多宽、多高：小字；主干的大名字也写在这儿的，连它一起，整截都照大名字那么宽 */
  const headOf = (stem: Stem): { half: number; tall: number } => {
    const crown = stem.bare && named(stem.trunk);
    if (!crown) return { half: nameHalf, tall: stem.says ? stem.length : 0 };
    return { half: trunkHalf, tall: trunkLengths.get(stem.trunk)! + (stem.says ? stem.length + CROWN.above : 0) };
  };
  const seeds = new Map(stems.map((stem) => [stem, hash(stem.key)]));

  /** 照这个空当、这种高矮排一回。已经比 most 宽了就不用排完：要的只是「超没超过」 */
  const place = (gap: number, luck: number, most = Infinity): { right: number; trunkNames: TrunkName[] } => {
    const row = standing(gap, widest);
    const trunkNames: TrunkName[] = [];
    let edge = 0;
    const take = (one: Taken) => {
      row.take(one);
      if (one.right > edge) edge = one.right;
    };
    let x = pad;
    let before: Stem | null = null;
    let trunk = -1;
    for (const stem of stems) {
      if (edge > most) break;
      const random = seeded(seeds.get(stem)! + luck * 7919);
      if (stem.trunk !== trunk) {
        const at = trunk < 0 ? pad + trunkHalf : edge + trunkHalf + gap * 2.4 + 5;
        if (stem.bare) {
          // 名字写在它自己顶上，不另占一列
        } else if (named(stem.trunk)) {
          const length = trunkLengths.get(stem.trunk)!;
          trunkNames.push({ trunk: stem.trunk, name: plan.trunks[stem.trunk]!.name, x: at, top: nameLine - length, bottom: nameLine });
          take({ right: at + trunkHalf, top: nameLine - length - 22, bottom: nameLine + 400, loose: 1.25 });
          x = at;
        } else {
          x = trunk < 0 ? pad : x + gap * 2;
        }
        if (!stem.bare) before = null;
      }
      const extra = before && (stem.trunk !== trunk || stem.branch !== before.branch) ? gap * 0.8 : 0;
      const [foot, roof] = [floor(x + 14), ceiling(x + 14)];
      const [leafWide, stalkWide, head] = [leafHalf(stem), stalkHalf(stem), headOf(stem)];
      const from = x + 3;
      const free = stem.bare ? BARE.edge + BARE.middle * (1 - Math.abs(side(x + 14)) ** 1.6) : LEVELS;
      row.sweep(from);
      let cheapest = Infinity;
      for (let level = 0; level < LEVELS; level++) {
        const y = foot - level * LEVEL_STEP - (random() - 0.5) * 9;
        const nameY = y - stem.tall - 5;
        // 一档比一档高：这一档顶出去了，后面的都顶出去；再高的一档怎么都不会更省，也不用试了
        if (level > 0 && (nameY - head.tall < roof || from + extra + level * 0.1 >= cheapest)) break;
        let at = row.clear(from, leafWide, y - stem.tall, y + 5);
        at = row.clear(at, stalkWide, y, box.height);
        if (head.tall) at = row.clear(at, head.half, nameY - head.tall, nameY);
        at += extra;
        const cost = at + (before ? Math.max(0, 70 - Math.abs(before.y - y)) * 0.03 : 0) + level * 0.1 + Math.max(0, level - free) * BARE.over + random() * 5;
        if (cost < cheapest) [cheapest, stem.x, stem.y, stem.nameY] = [cost, at, y, nameY];
      }
      const { x: at, y, nameY } = stem;
      take({ right: at + leafHalf(stem), top: y - stem.tall, bottom: y + 5, loose: 1 });
      take({ right: at + stem.thick / 2 + 1, top: y, bottom: box.height, loose: 1 });
      if (head.tall) take({ right: at + head.half, top: nameY - head.tall, bottom: nameY, loose: 1 });
      const crown = stem.bare && named(stem.trunk) && crownOf(stem, plan.trunks[stem.trunk]!.name, trunkLengths.get(stem.trunk)!, trunkSize);
      if (crown) trunkNames.push(crown);
      x = Math.max(x, at - 9);
      trunk = stem.trunk;
      before = stem;
    }
    return { right: edge, trunkNames };
  };

  const room = width - pad;
  let [best, luck] = [Infinity, 0];
  for (let i = 0; i < TRIES; i++) {
    const { right } = place(LEAST_GAP, i, best);
    if (right < best) [best, luck] = [right, i];
  }
  if (best > room) return { needs: best + pad };
  let [low, high] = [LEAST_GAP, MOST_GAP];
  for (let i = 0; i < 15; i++) {
    const gap = (low + high) / 2;
    if (place(gap, luck, room).right > room) high = gap;
    else low = gap;
  }
  const { right, trunkNames } = place(low, luck);
  // 剩下的空当两边平分，树才站在正中
  const slack = Math.max(0, room - right) / 2;
  for (const stem of stems) stem.x += slack;
  for (const name of trunkNames) name.x += slack;
  return { stems, trunkNames, gap: low };
}
