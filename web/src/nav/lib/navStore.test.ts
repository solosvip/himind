import { describe, expect, it } from 'vitest';
import { kbPage } from './history';
import { navBeforeChange, navGo, navOpen } from './navStore';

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
});
