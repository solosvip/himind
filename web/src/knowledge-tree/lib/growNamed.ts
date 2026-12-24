// 最近更新那一页的树：只写亮着的那几处的名字，别的叶子可以缩小让地方。摆得下就把这一屏几回要写的名字都先留好位置，
// 换着点时树不挪；留不下只给点中的这一回留。只有计算。
import type { KnowledgeTree } from '../../bridge';
import type { Measure, Squeeze } from './arrange';
import { boxOf, lay, type Grown, type Size } from './grow';
import { grainsFor, planOf, type Grain } from './plan';
import { roomFor, titlesOf, type Chains } from './titles';

export interface Named {
  /** 点中的这一回动到的几处 */
  now: Chains;
  /** 这一屏几回各动到哪几处（点中的这一回在里面） */
  all: readonly Chains[];
}

/** 挤的时候一步步退：没写名字的叶子缩小，最后只留亮着那几根主干的名字 */
const TIGHTER: readonly Squeeze[] = [{ leaf: 0.8 }, { leaf: 0.64 }, { leaf: 0.64, fewTrunks: true }, { leaf: 0.6, lead: 0.8, fewTrunks: true }];

export function growNamed(tree: KnowledgeTree, shown: Size, measure: Measure, since: string, { now, all }: Named): Grown {
  const box = boxOf(shown);
  const grains = grainsFor(tree);
  const attempt = (grain: Grain, entries: readonly Chains[], squeeze: Squeeze, width = box.width) => {
    const plan = planOf(tree, grain, since);
    return lay(plan, tree, { width, height: box.height }, measure, 0, 0, true, { ...squeeze, names: roomFor(plan, entries) });
  };
  const written = (grown: Grown): Grown => {
    const says = titlesOf(grown.plan, now);
    return { ...grown, stems: grown.stems.map((stem) => ({ ...stem, says: says.get(stem.key) ?? '' })) };
  };
  for (const entries of [all, [now]]) {
    for (const grain of grains) {
      const out = attempt(grain, entries, {});
      if (!('needs' in out)) return written(out);
    }
  }
  const coarsest = grains[grains.length - 1]!;
  for (const squeeze of TIGHTER) {
    const out = attempt(coarsest, [now], squeeze);
    if (!('needs' in out)) return written(out);
  }
  for (let width = Math.ceil(box.width * 1.15); ; width = Math.ceil(width * 1.15)) {
    const out = attempt(coarsest, [now], TIGHTER[TIGHTER.length - 1]!, width);
    if (!('needs' in out)) return written(out);
  }
}
