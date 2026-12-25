// 「开始使用」清单的格式（第 1 段第 36 张第二件）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { createShell, type Transport } from './shell';
import { parseStart, START_KEYS } from './startProtocol';

describe('「开始使用」清单', () => {
  test('样例读得懂、七件照顺序；不认识的一件、做没做不是真假、没写关没关掉的整个不认', () => {
    expect(parseStart(samples.start)).toEqual({
      items: [
        { key: 'plugin', done: true },
        { key: 'phone', done: false },
        { key: 'github', done: false },
        { key: 'backup', done: false },
        { key: 'ai', done: true },
        { key: 'old_tweets', done: false },
        { key: 'semantic', done: false },
      ],
      hidden: false,
    });
    expect(parseStart(samples.start)?.items.map((item) => item.key)).toEqual([...START_KEYS]);
    expect(parseStart({ ...samples.start, items: [{ key: 'asr', done: true }] })).toBeNull();
    expect(parseStart({ ...samples.start, items: [{ key: 'plugin', done: 'yes' }] })).toBeNull();
    expect(parseStart({ items: samples.start.items })).toBeNull();
    expect(parseStart(null)).toBeNull();
  });

  test('读清单、关闭清单发的和样例一样（防：后台读不懂网页发的，点了「关闭清单」没反应）', async () => {
    const sent: { type: string; id: number }[] = [];
    let receive: (raw: unknown) => void = () => {};
    const transport: Transport = { post: (message) => sent.push(message as { type: string; id: number }), listen: (listener) => void (receive = listener) };
    const shell = createShell(transport);
    const answer = () => receive({ type: 'response', id: sent[sent.length - 1]?.id, status: 200, body: samples.start });

    const reading = shell.start.read();
    expect({ ...sent[sent.length - 1], id: samples.webToShell.requestStart.id }).toEqual(samples.webToShell.requestStart);
    answer();
    expect((await reading).ok).toBe(true);

    const hiding = shell.start.setHidden(true);
    expect({ ...sent[sent.length - 1], id: samples.webToShell.hideStart.id }).toEqual(samples.webToShell.hideStart);
    answer();
    expect(await hiding).toEqual({ ok: true, value: parseStart(samples.start) });
  });
});
