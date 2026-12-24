import { describe, expect, it, vi } from 'vitest';
import type { Result, Shell } from '../../bridge';
import { createFeed } from './feed';

interface Slice {
  total: number;
  rows: { id: string }[];
}

type Listener = Parameters<Shell['subscribe']>[0];

/** 一个假后台：一共 total 条，一回给两条 */
function backend(total: number) {
  let listener: Listener = () => {};
  const offsets: number[] = [];
  let broken = false;
  let ids = Array.from({ length: total }, (_, i) => `a${i}`);
  return {
    shell: { subscribe: (one: Listener) => ((listener = one), () => {}) },
    async fetch(offset: number): Promise<Result<Slice>> {
      offsets.push(offset);
      if (broken) return { ok: false, reason: 'offline', message: '无法连接后台' };
      return { ok: true, value: { total: ids.length, rows: ids.slice(offset, offset + 2).map((id) => ({ id })) } };
    },
    offsets,
    add: (id: string) => (ids = [id, ...ids]),
    cut: () => (broken = true),
    changed: () => listener({ type: 'kb' }),
  };
}

const ids = (feed: { get(): unknown }) => (feed.get() as { value: Slice }).value.rows.map((row) => row.id);

describe('一截一截要的长列', () => {
  it('先要头一截；看到底了接着要；全要到了就不再问', async () => {
    const back = backend(5);
    const feed = createFeed<Slice>(back.shell, back.fetch);
    await vi.waitFor(() => expect(ids(feed)).toEqual(['a0', 'a1']));
    feed.more();
    await vi.waitFor(() => expect(ids(feed)).toEqual(['a0', 'a1', 'a2', 'a3']));
    feed.more();
    await vi.waitFor(() => expect(ids(feed)).toHaveLength(5));
    const asked = back.offsets.length;
    feed.more();
    expect(back.offsets.length).toBe(asked);
  });

  it('前头又来了新的：照原来看到哪重要一遍，重复的只留一份', async () => {
    const back = backend(4);
    const feed = createFeed<Slice>(back.shell, back.fetch);
    feed.subscribe(() => {});
    await vi.waitFor(() => expect(ids(feed)).toHaveLength(2));
    feed.more();
    await vi.waitFor(() => expect(ids(feed)).toHaveLength(4));
    back.add('new');
    back.changed();
    await vi.waitFor(() => expect(ids(feed)).toEqual(['new', 'a0', 'a1', 'a2']));
  });

  it('要不到时留着上一回的', async () => {
    const back = backend(2);
    const feed = createFeed<Slice>(back.shell, back.fetch);
    feed.subscribe(() => {});
    await vi.waitFor(() => expect(ids(feed)).toHaveLength(2));
    back.cut();
    back.changed();
    await vi.waitFor(() => expect(back.offsets).toHaveLength(2));
    // 那一回失败也走完了再看
    await new Promise((done) => setTimeout(done, 0));
    expect(ids(feed)).toEqual(['a0', 'a1']);
  });
});
