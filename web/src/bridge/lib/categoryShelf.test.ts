// 停用、重新启用分类的格式（GitHub这条线第 17 张）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseShelf } from './categoryProtocol';
import { createShell } from './shell';

describe('停用的分类', () => {
  test('后台回的读得懂：没图标的是 null，一起停用的子分类都在；读不懂的整个不认', () => {
    expect(parseShelf(samples.categoryShelf)).toEqual([
      { id: 1, name: '效率工具', icon: 'note', source: 'github', children: ['终端'], at: new Date('2026-11-19T03:20:00Z') },
      { id: 2, name: '游戏', icon: null, source: 'github', children: [], at: new Date('2026-11-19T02:00:00Z') },
    ]);
    const [one] = samples.categoryShelf.shelved;
    for (const wrong of [{ id: '1' }, { name: 3 }, { at: '昨天' }, { children: [3] }, { icon: 3 }, { source: 3 }]) {
      expect(parseShelf({ shelved: [{ ...one, ...wrong }] })).toBeNull();
    }
    expect(parseShelf({})).toBeNull();
  });

  test('网页发的三条和样例一样（编号是发的第几条，不比）；搬到尚未归类的不写 to', () => {
    const sent: { body?: string }[] = [];
    const { categories } = createShell({ post: (message) => sent.push(message as { body?: string }), listen: () => {} });
    void categories.shelve(3, 4);
    void categories.shelf();
    void categories.unshelve(1);
    const web = samples.webToShell;
    const wanted = [web.shelveCategory, web.requestShelf, web.unshelveCategory];
    expect(sent.slice(-3).map((one, at) => ({ ...one, id: wanted[at]!.id }))).toEqual(wanted);
    void categories.shelve(3, null);
    expect(sent.at(-1)?.body).toBe('{"id":3}');
  });
});
