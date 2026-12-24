import { describe, expect, it } from 'vitest';
import { kbPage } from './history';
import { navBack, navBeforeChange, navBeforeTrail, navFollow, navGo, navOpen } from './navStore';

describe('换页以前叫一声', () => {
  it('换页叫一次、带着从哪到哪；同一页里开一条详情不叫（防：过渡在不该走的时候走）', () => {
    const calls: string[] = [];
    navGo(kbPage(), { root: true });
    const off = navBeforeChange((from, to) => calls.push(`${from.path.join('/')}>${to.path.join('/')}`));
    navGo(kbPage(['node', 'a']));
    navOpen(3);
    off();
    navGo(kbPage(['topic', 'b']));
    expect(calls).toEqual(['>node/a']);
  });

  it('同一页里点到相近的另一条、退回来各叫一声，带着要打开的那条；在列表里换着看、换页都不叫', () => {
    const calls: number[] = [];
    navGo(kbPage(['topic', 'c']));
    navOpen(3);
    const off = navBeforeTrail((to) => calls.push(to));
    navOpen(4);
    navFollow({ from: { id: 4, name: 'd' }, to: 5 });
    navBack();
    navGo(kbPage(['node', 'e']));
    off();
    expect(calls).toEqual([5, 4]);
  });
});
