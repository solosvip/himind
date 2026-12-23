// 四周的说明放不放得下：树上的名字、叶子排进了它那一块，就收起来让给树。
import type { Stem, TrunkName } from './arrange';

/** 左上角那几行占到哪（全套、只留第一行），右上角图例占到哪。照 knowledgeTree.css 的摆法 */
const INTRO = { right: 372, full: 190, line: 44 };
const LEGEND = { width: 196, bottom: 146 };

export interface Around {
  intro: 'full' | 'line' | 'none';
  legend: boolean;
}

interface Taken {
  left: number;
  right: number;
  top: number;
}

export function aroundOf(
  stems: readonly Stem[],
  trunkNames: readonly TrunkName[],
  size: { width: number; nameSize: number; trunkSize: number },
): Around {
  const names = (x: number, half: number, top: number): Taken => ({ left: x - half, right: x + half, top });
  const taken = [
    ...trunkNames.map((name) => names(name.x, size.trunkSize * 0.56, name.top)),
    ...stems.map((stem) => names(stem.x, stem.radius + 1.5, stem.y - stem.tall)),
    ...stems.flatMap((stem) => (stem.says ? [names(stem.x, size.nameSize * 0.56, stem.nameY - stem.length)] : [])),
  ];
  const inIntro = (bottom: number) => taken.some((one) => one.left < INTRO.right && one.top < bottom);
  return {
    intro: !inIntro(INTRO.full) ? 'full' : !inIntro(INTRO.line) ? 'line' : 'none',
    legend: !taken.some((one) => one.right > size.width - LEGEND.width && one.top < LEGEND.bottom),
  };
}
