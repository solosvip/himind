// 旧 Mac 多存的收藏并入这台（备份整理第 11 张）的格式：后台照样例写的网页读得懂，网页发的和样例一样
// （app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { MAC_EXTRA_TITLES, parseMacExtra } from './macsProtocol';
import { createShell, type Transport } from './shell';

/** 接一个假的传话，发出去的记下来，回话照 answer 回 */
function wired(answer: (message: { method: string; path: string }) => unknown) {
  const sent: { type: string; id: number; method: string; path: string; body?: string }[] = [];
  let receive: (raw: unknown) => void = () => {};
  const transport: Transport = {
    post: (message) => {
      const one = message as (typeof sent)[number];
      sent.push(one);
      queueMicrotask(() => receive({ type: 'response', id: one.id, status: 200, body: answer(one) }));
    },
    listen: (listener) => void (receive = listener),
  };
  return { shell: createShell(transport), sent };
}

describe('旧 Mac 多存的并入这台', () => {
  test('多存了哪几条读得懂：叫什么、几条、前几条的来源和标题', () => {
    expect(parseMacExtra(samples.macExtra)).toEqual({
      name: 'MacBook Pro',
      count: 5,
      items: [
        { source: 'x', title: '虚构推文：独立开发者的第一年，我做对和做错的几件事' },
        { source: 'wechat', title: '虚构文章：一文看懂 Mac 上的本地大模型' },
        { source: 'xhs', title: '虚构笔记：一件大衣的五种搭法' },
      ],
    });
    expect(samples.macExtra.items).toHaveLength(MAC_EXTRA_TITLES);
    expect(parseMacExtra({ name: 'MacBook Pro', count: 0, items: [] })?.count, '没有多存的').toBe(0);
  });

  test('读不懂的整个不要（防：列出的条数和说的几条对不上、一条没有标题）', () => {
    const { macExtra } = samples;
    expect(parseMacExtra({ ...macExtra, count: 2 }), '列的比说的多').toBeNull();
    expect(parseMacExtra({ ...macExtra, count: 1.5 })).toBeNull();
    expect(parseMacExtra({ ...macExtra, items: [{ source: 'x' }] })).toBeNull();
    expect(parseMacExtra({ ...macExtra, count: 9, items: [...macExtra.items, macExtra.items[0]] }), '比确认框列的多').toBeNull();
    expect(parseMacExtra({ ...macExtra, name: null })).toBeNull();
  });

  test('问多存了哪几条、答已不用并入，发的和样例一样；只答已不用的照旧不带 merge（防：后台读不懂，或者不想并的也并了）', async () => {
    const { shell, sent } = wired((one) => (one.path === '/v1/backup/macs/extra' ? samples.macExtra : samples.backup));
    const same = (name: 'requestMacsExtra' | 'mergeOldMac') => expect({ ...sent.at(-1), id: samples.webToShell[name].id }).toEqual(samples.webToShell[name]);
    const extra = await shell.backup.macsExtra();
    expect(extra.ok && extra.value.count).toBe(5);
    same('requestMacsExtra');
    expect((await shell.backup.macs('retired', true)).ok).toBe(true);
    same('mergeOldMac');
    expect((await shell.backup.macs('retired')).ok).toBe(true);
    expect(sent.at(-1)?.body).toBe('{"choice":"retired"}');
  });
});
