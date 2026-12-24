// 往右边引线从树上哪儿起：那一处的叶子面上一点，长在哪根枝上（同一根枝上的线收成一股）。只有计算。
import type { Grown } from './grow';
import { spotsFor } from './lit';
import type { Chains } from './titles';

/** 起点在叶子面上多高处（叶子半径的几成），再往右让一点 */
const FACE = 0.5;
const ASIDE = 3;

export interface Tip {
  at: readonly [x: number, y: number];
  stem: string;
}

/** 每一处一个，顺序照 chains；一根茎上好几片叶子认准那一片，只画到分支的从最上面那片起；树上没有的是 null */
export function tipsOf(grown: Pick<Grown, 'stems' | 'plan'>, chains: Chains): (Tip | null)[] {
  return chains.map((chain) => {
    const [spot] = spotsFor(grown, [chain]);
    const stem = spot && grown.stems.find((one) => one.key === spot.stem);
    const leaf = stem?.leaves.find((one) => one.key === spot!.leaf) ?? stem?.leaves.at(-1);
    if (!stem || !leaf) return null;
    const turn = (leaf.turn * Math.PI) / 180;
    return { at: [stem.x + Math.sin(turn) * leaf.radius * FACE + ASIDE, stem.y - leaf.up - Math.cos(turn) * leaf.radius * FACE], stem: stem.key };
  });
}
