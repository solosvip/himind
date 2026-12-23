// 搜索结果的列表数据（第 1 段第 18 张工单）：后台回的一段不写一共几条（不挡第一屏），列表先按装到的算，另外数好了再换上真的。
import { describe, expect, test } from 'vitest';
import { createTimeFeed, MOVE, WINDOW } from './itemsFeed';
import { fakeShell, item } from './itemsFeedFake';

describe('搜索结果（第 18 张工单）：后台回的一段不写一共几条，另外数', () => {
  const found = (ids: number[], start = 0) => ({ ok: true as const, value: { items: ids.map((id) => item(id)), start, total: null } });
  const many = (from: number, count: number) => Array.from({ length: count }, (_, n) => from - n);
  const search = { q: '提示词' };

  test('回来的比要的少：到头了，正好这么多条，不用等数', async () => {
    const line = fakeShell();
    line.shell.counts = () => new Promise(() => {});
    const feed = createTimeFeed(line.shell, 'x', { search });
    expect(feed.snapshot().counted).toBe(false);
    feed.start();
    await line.answer(found([5, 3]));
    expect(feed.snapshot()).toMatchObject({ total: 2, counted: true, status: 'ready' });
  });

  test('装满了一段：先算「至少还有一条」（工具栏不写条数），数好了换上真的；数的时候带着同样的条件', async () => {
    const line = fakeShell();
    let answerCount: (total: number) => void = () => {};
    const counted: unknown[] = [];
    line.shell.counts = (query) => {
      counted.push(query);
      return new Promise((resolve) => (answerCount = (total) => resolve({ ok: true, value: { total, newest: null, oldest: null, counts: [] } })));
    };
    const feed = createTimeFeed(line.shell, 'x', { search, filter: 'unread' });
    feed.start();
    await line.answer(found(many(WINDOW + 10, WINDOW)));
    expect(feed.snapshot()).toMatchObject({ total: WINDOW + 1, counted: false });
    expect(counted).toEqual([expect.objectContaining({ source: 'x', search, filter: 'unread', edges: [] })]);
    answerCount(WINDOW + 812);
    await new Promise((resolve) => setTimeout(resolve, 0));
    expect(feed.snapshot()).toMatchObject({ total: WINDOW + 812, counted: true });
  });

  test('往下接着装到头了：一共几条就是装到的最后一条（防：数还没回来，列表以为后面还有、一直转）', async () => {
    const line = fakeShell();
    line.shell.counts = () => new Promise(() => {});
    const feed = createTimeFeed(line.shell, 'x', { search });
    feed.start();
    await line.answer(found(many(WINDOW + 10, WINDOW)));
    // 看到这一段的最后一条（编号 11）：往下接着要
    feed.viewing(11);
    expect(line.asked.at(-1)).toEqual({ page: expect.objectContaining({ search, limit: MOVE, at: { before: 11 } }) });
    await line.answer(found([3, 2, 1], WINDOW));
    expect(feed.snapshot()).toMatchObject({ total: WINDOW + 3, counted: true });
  });

  test('搜到的那句（待定第 44 张）：一条变了按编号再要回来的那份不带它，换上时留着原来的（防：打开第一条标成读过，它下面那句就没了）', async () => {
    const line = fakeShell();
    line.shell.counts = () => new Promise(() => {});
    const feed = createTimeFeed(line.shell, 'x', { search });
    feed.start();
    await line.answer({ ok: true, value: { items: [{ ...item(5), snippet: '…正文里的提示词' }, item(3)], start: 0, total: null } });
    line.say({ type: 'changed', ids: [5] });
    await line.answer({ ok: true, value: [{ ...item(5), read: true }] });
    expect(feed.snapshot().items[0]).toMatchObject({ id: 5, read: true, snippet: '…正文里的提示词' });
  });
});
