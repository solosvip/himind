// 最近更新那一页的树：只写亮着的那几处的名字，别的叶子可以缩小让地方。摆得下就把这一屏几回要写的名字都先留好位置，
// 换着点时树不挪；留不下只给点中的这一回留。只有计算。
import type { KnowledgeTree } from '../../bridge';
import { crownOf, type Measure, type Squeeze } from './arrange';
import { boxOf, lay, type Grown, type Size } from './grow';
import { grainsFor, planOf, type Grain, type Plan } from './plan';
import { roomFor, titlesOf, type Chains } from './titles';

export interface Named {
  /** 点中的这一回动到的几处 */
  now: Chains;
  /** 这一屏几回各动到哪几处（点中的这一回在里面） */
  all: readonly Chains[];
}

/** 一种摆法：一片叶子代表什么、别的让多少 */
interface Way {
  grain: Grain;
  squeeze: Squeeze;
}

/** 挤的时候先让没写名字的叶子缩小 */
const SHRINK: readonly Squeeze[] = [{ leaf: 0.8 }, { leaf: 0.64 }];
/** 只给点中的这一回留地方时还能再让：没亮的主干不写名字，最后亮着的也缩一点 */
const TIGHTER: readonly Squeeze[] = [...SHRINK, { leaf: 0.64, fewTrunks: true }, { leaf: 0.6, lead: 0.8, fewTrunks: true }];

/** 从宽松到挤：几种画法先照原样摆，都摆不下再拿最粗的那种让 */
const waysOf = (grains: readonly Grain[], squeezes: readonly Squeeze[]): Way[] => [
  ...grains.map((grain) => ({ grain, squeeze: {} })),
  ...squeezes.map((squeeze) => ({ grain: grains.at(-1)!, squeeze })),
];

export function growNamed(tree: KnowledgeTree, shown: Size, measure: Measure, since: string, { now, all }: Named): Grown {
  const box = boxOf(shown);
  const plans = new Map<Grain, Plan>();
  const planFor = (grain: Grain): Plan => plans.get(grain) ?? plans.set(grain, planOf(tree, grain, since)).get(grain)!;
  const written = (grown: Grown): Grown => {
    const titles = titlesOf(grown.plan, now);
    const stems = grown.stems.map((stem) => {
      const says = titles.get(stem.key) ?? '';
      return { ...stem, says, length: says ? measure(says, grown.nameSize, false) : 0 };
    });
    // 写在一枝顶上的主干名字：挨着这一回真写出来的小字，没写小字的落到叶子上头
    const trunkNames = grown.trunkNames.flatMap((name) => {
      if (name.lift === undefined) return name;
      const long = measure(name.name, grown.trunkSize, true);
      return crownOf(stems.find((stem) => stem.trunk === name.trunk)!, name.name, long, grown.trunkSize) ?? [];
    });
    return { ...grown, stems, trunkNames };
  };
  const attempt = ({ grain, squeeze }: Way, entries: readonly Chains[], width = box.width): Grown | null => {
    const plan = planFor(grain);
    const out = lay(plan, tree, { width, height: box.height }, measure, 0, 0, true, { ...squeeze, names: roomFor(plan, entries, measure) });
    return 'needs' in out ? null : written(out);
  };
  // 「一根主干一根茎」只剩几根光杆，看不出长到哪个主题上：叶子缩到头还摆不下才用它
  const grains = grainsFor(tree);
  const [fine, coarse] = [grains.filter((grain) => grain !== 'branch'), grains.filter((grain) => grain === 'branch')];
  for (const grains of [fine, coarse].filter((some) => some.length > 0)) {
    for (const [entries, squeezes] of [[all, SHRINK], [[now], TIGHTER]] as const) {
      for (const way of waysOf(grains, squeezes)) {
        const out = attempt(way, entries);
        if (out) return out;
      }
    }
  }
  const last: Way = { grain: grains.at(-1)!, squeeze: TIGHTER.at(-1)! };
  for (let width = Math.ceil(box.width * 1.15); ; width = Math.ceil(width * 1.15)) {
    const out = attempt(last, [now], width);
    if (out) return out;
  }
}
