// 一根根茎往右排：每根挑一个高度，挑能靠得最左的那个；名字、叶子、茎谁也不碰谁。主干的大名字站在它第一根茎的左边。
// 放得下就把空当匀开，放不下就说放不下，让 grow.ts 换一种画法。只有计算，不碰页面。
import { clamp, mix } from '../../strands';
import type { Plan, PlanLeaf, PlanStem } from './plan';
import { hash, seeded } from './seeded';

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

/** 两样东西之间至少空这么多，再少就算放不下 */
const LEAST_GAP = 2.4;
const MOST_GAP = 60;
/** 换这么多种高矮的排法，挑最省地方的 */
const TRIES = 24;
/** 每根茎试这么多个高度，一档差这么多 */
const LEVELS = 22;
const LEVEL_STEP = 24;

/** 一根茎长什么样：几片叶子、多大、名字多长 */
function shapeOf(plan: PlanStem, { scale, nameSize }: Ground, measure: Measure, { leaf = 1, lead = 1, names }: Squeeze): Stem {
  const lines = plan.leaves.reduce((sum, one) => sum + one.lines.length, 0);
  const says = names ? (names.get(plan.key) ?? '') : plan.name;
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

/** 占着的一块地方：左右、上下，和挨着它要空几倍的空当 */
interface Taken {
  left: number;
  right: number;
  top: number;
  bottom: number;
  loose: number;
}

export interface Arranged {
  stems: Stem[];
  trunkNames: TrunkName[];
  /** 名字和叶子之间实际空了多少 */
  gap: number;
}

export function arrange(plan: Plan, box: Box, ground: Ground, measure: Measure, squeeze: Squeeze = {}): Arranged | { needs: number } {
  const { width } = box;
  const { scale, pad, nameSize, trunkSize, nameLine, corners } = ground;
  const side = (x: number) => (x - width / 2) / (width / 2);
  // 名字最高到哪：中间的能长高，两边的矮；角上写着字的让开
  const ceiling = (x: number) => {
    const arch = mix(74, 250, Math.abs(side(x)) ** 1.6 * (corners ? 1 : 0.6));
    const left = corners && x < corners.left.width ? corners.left.height : 0;
    const right = corners && x > width - corners.right.width ? corners.right.height : 0;
    return Math.max(arch, left, right);
  };
  const floor = (x: number) => ground.ground - 226 * scale + 34 * scale * side(x) ** 2;

  const stems = plan.stems.map((stem) => shapeOf(stem, ground, measure, squeeze));
  const lively = new Set(stems.filter((stem) => stem.says).map((stem) => stem.trunk));
  const trunkLengths = new Map(plan.trunks.map(({ name }, i) => [i, measure(name, trunkSize, true)]));

  const place = (gap: number, luck: number): { right: number; trunkNames: TrunkName[] } => {
    const taken: Taken[] = [];
    const trunkNames: TrunkName[] = [];
    let edge = 0;
    const take = (one: Taken) => {
      taken.push(one);
      if (one.right > edge) edge = one.right;
    };
    let x = pad;
    let before: Stem | null = null;
    let trunk = -1;
    for (const stem of stems) {
      const random = seeded(hash(stem.key) + luck * 7919);
      if (stem.trunk !== trunk) {
        const half = trunkSize * 0.56;
        const at = trunk < 0 ? pad + half : edge + half + gap * 2.4 + 5;
        if (!squeeze.fewTrunks || lively.has(stem.trunk)) {
          const length = trunkLengths.get(stem.trunk)!;
          trunkNames.push({ trunk: stem.trunk, name: plan.trunks[stem.trunk]!.name, x: at, top: nameLine - length, bottom: nameLine });
          take({ left: at - half, right: at + half, top: nameLine - length - 22, bottom: nameLine + 400, loose: 1.25 });
          x = at;
        } else {
          x = trunk < 0 ? pad : x + gap * 2;
        }
        before = null;
      }
      const extra = before && stem.trunk === trunk && stem.branch !== before.branch ? gap * 0.8 : 0;
      const leafHalf = stem.radius + 1.5;
      const nameHalf = nameSize * 0.56;
      let best: { cost: number; x: number; y: number; nameY: number } | null = null;
      for (let level = 0; level < LEVELS; level++) {
        const y = floor(x + 14) - level * LEVEL_STEP - (random() - 0.5) * 9;
        const nameY = y - stem.tall - 5;
        if (nameY - stem.length < ceiling(x + 14) && level > 0) continue;
        const parts: [half: number, top: number, bottom: number][] = [
          [leafHalf, y - stem.tall, y + 5],
          [stem.thick / 2 + 1, y, box.height],
        ];
        if (stem.says) parts.push([nameHalf, nameY - stem.length, nameY]);
        let at = x + 3;
        for (const [half, top, bottom] of parts) {
          for (const one of taken) if (one.top < bottom && one.bottom > top) at = Math.max(at, one.right + half + one.loose * gap);
        }
        at += extra;
        const cost = at + (before ? Math.max(0, 70 - Math.abs(before.y - y)) * 0.03 : 0) + level * 0.1 + random() * 5;
        if (!best || cost < best.cost) best = { cost, x: at, y, nameY };
      }
      Object.assign(stem, { x: best!.x, y: best!.y, nameY: best!.nameY });
      const { x: at, y, nameY } = stem;
      take({ left: at - leafHalf, right: at + leafHalf, top: y - stem.tall, bottom: y + 5, loose: 1 });
      take({ left: at - stem.thick / 2 - 1, right: at + stem.thick / 2 + 1, top: y, bottom: box.height, loose: 1 });
      if (stem.says) take({ left: at - nameHalf, right: at + nameHalf, top: nameY - stem.length, bottom: nameY, loose: 1 });
      x = Math.max(x, at - 9);
      trunk = stem.trunk;
      before = stem;
    }
    return { right: edge, trunkNames };
  };

  const room = width - pad;
  let [best, luck] = [Infinity, 0];
  for (let i = 0; i < TRIES; i++) {
    const { right } = place(LEAST_GAP, i);
    if (right < best) [best, luck] = [right, i];
  }
  if (best > room) return { needs: best + pad };
  let [low, high] = [LEAST_GAP, MOST_GAP];
  for (let i = 0; i < 15; i++) {
    const gap = (low + high) / 2;
    if (place(gap, luck).right > room) high = gap;
    else low = gap;
  }
  const { right, trunkNames } = place(low, luck);
  // 剩下的空当两边平分，树才站在正中
  const slack = Math.max(0, room - right) / 2;
  for (const stem of stems) stem.x += slack;
  for (const name of trunkNames) name.x += slack;
  return { stems, trunkNames, gap: low };
}
