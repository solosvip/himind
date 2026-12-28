import { describe, expect, it } from 'vitest';
import { textWidth } from '../../tweet';
import { leafRoom, type Sprig } from './leafRoom';

const FONT = 13, GAP = 16;

/** 照浏览器的算法把那段算式算出来：正文宽 wide */
function solve(sprigs: Sprig[], wide: number) {
  const said = leafRoom(sprigs, `${sprigs.length - 1} * ${GAP}px`);
  const js = said.replaceAll('min(', 'Math.min(').replaceAll('100cqw', String(wide)).replaceAll(/([\d.]+)em/g, `($1 * ${FONT})`).replaceAll('px', '');
  return Number(new Function(`return ${js}`)());
}

/** 一片占这么宽时，整排多宽 */
const total = (sprigs: Sprig[], leaf: number) =>
  sprigs.reduce((sum, one) => sum + Math.max(one.many * leaf, one.label * FONT), 0) + (sprigs.length - 1) * GAP;

const sprig = (name: string, many: number): Sprig => ({ many, label: textWidth(`${name} ${many}`) });

describe('题目下面那排叶子一片占多宽', () => {
  const pages = [
    [sprig('已证实', 1), sprig('单一来源', 27), sprig('观点', 8)],
    [sprig('单一来源', 60)],
    [sprig('已证实', 9), sprig('单一来源', 11), sprig('有争议', 2), sprig('有误', 1), sprig('观点', 14)],
    [sprig('已证实', 20), sprig('单一来源', 20), sprig('观点', 20)],
  ];

  it('都放得下，而且再宽一像素就放不下（防：叶子被挤到下一行，或者明明有地方却缩成一团）', () => {
    for (const sprigs of pages) {
      for (const wide of [400, 540, 620]) {
        const leaf = solve(sprigs, wide);
        expect(total(sprigs, leaf)).toBeLessThanOrEqual(wide + 1);
        expect(total(sprigs, leaf + 1)).toBeGreaterThan(wide);
      }
    }
  });

  it('叶子少的那一枝照底下的字留地方，不跟着叶子算（防：只有一片的那枝，字压到旁边一枝上）', () => {
    const [one, many] = [sprig('已证实', 1), sprig('单一来源', 40)];
    expect(solve([one, many], 540) * 40).toBeCloseTo(540 - GAP - one.label * FONT, 0);
  });
});
