// 最近更新里树上写哪几个名字：只写亮着的那几处。一根茎上只亮一个主题的写那个主题的名字，亮几个的写分支名。
import type { Measure } from './arrange';
import { spotsFor } from './lit';
import type { Plan } from './plan';

/** 一回动到的几处，每处一串号 */
export type Chains = readonly (readonly string[])[];

/** 这一回每根茎上写什么；没有点到的茎不在里面 */
export function titlesOf(plan: Pick<Plan, 'stems' | 'trunks'>, chains: Chains): Map<string, string> {
  const at = new Map<string, Set<string | null>>();
  for (const spot of spotsFor({ stems: plan.stems, plan }, chains)) at.set(spot.stem, (at.get(spot.stem) ?? new Set()).add(spot.leaf));
  return new Map(
    plan.stems.flatMap((stem): [string, string][] => {
      const leaves = at.get(stem.key);
      if (!leaves) return [];
      const only = !stem.single && leaves.size === 1 ? stem.leaves.find((leaf) => leaves.has(leaf.key)) : undefined;
      return [[stem.key, only?.name ?? stem.title]];
    }),
  );
}

/** 这一屏几回各要写什么，每根茎照量出来最长的那个留地方：换着点时树不挪。中英混着写，字数多的不一定长 */
export function roomFor(plan: Pick<Plan, 'stems' | 'trunks'>, entries: readonly Chains[], measure: Measure): Map<string, string> {
  const room = new Map<string, string>();
  const long = (text: string | undefined) => (text ? measure(text, 100, false) : 0);
  for (const entry of entries) {
    for (const [stem, text] of titlesOf(plan, entry)) if (long(text) > long(room.get(stem))) room.set(stem, text);
  }
  return room;
}
