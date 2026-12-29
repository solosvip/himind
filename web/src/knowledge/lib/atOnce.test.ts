import { describe, expect, it, vi } from 'vitest';
import type { Entry, EntryList, EntryRow, Idea, KnowledgeChange, Result } from '../../bridge';
import { createAsk } from './asked';
import { atOnce, markOf } from './atOnce';
import { createPages } from './entryPages';

const shell = () => ({ subscribe: (() => () => {}) as never });
const direction = { id: 'd0000000004', name: '选题' } as EntryList['direction'];
const idle: Idea = { state: 'unwritten', at: null, url: null, due: null, late: null };
const rows = ['a', 'b'].map((id) => ({ id, starred: false, idea: idle }) as EntryRow);
const star: KnowledgeChange = { op: 'star', id: 'b', on: true };

/** 一份两行的列表和其中一行的条目页 */
async function held() {
  const pages = createPages(shell(), async () => ({ ok: true, value: { direction, offset: 0, total: 2, rows } as unknown as EntryList }), false);
  const entry = createAsk(shell(), async () => ({ ok: true, value: { id: 'b', starred: false, idea: idle } as Entry }) as Result<Entry>);
  await vi.waitFor(() => expect([pages.get().phase, entry.get().phase]).toEqual(['ready', 'ready']));
  const each = <T,>(what: (one: Pick<EntryRow, 'starred' | 'idea'>) => T): T[] | null => {
    const list = pages.get();
    const page = entry.get();
    if (list.phase !== 'ready' || page.phase !== 'ready') return null;
    return [...list.value.sections[0]!.rows, page.value].map(what);
  };
  return { held: { entry, lists: [pages] }, starred: () => each((one) => one.starred), states: () => each((one) => one.idea!.state) };
}

describe('标星', () => {
  it('后台还没回话，手上那一行和条目页已经换了，别的行不动（防点了星要等一下才亮）', async () => {
    const at = await held();
    let reply: (result: Result<null>) => void = () => {};
    const done = atOnce(at.held, 'b', star, () => new Promise<Result<null>>((resolve) => (reply = resolve)));
    expect(at.starred()).toEqual([false, true, true]);
    reply({ ok: true, value: null });
    await done;
    expect(at.starred()).toEqual([false, true, true]);
  });

  it('没改成：退回原样，原因交回去（防界面上亮着、其实没标上）', async () => {
    const at = await held();
    const done = await atOnce(at.held, 'b', star, async () => ({ ok: false, reason: 'offline', message: '无法连接后台' }) as Result<null>);
    expect(done).toMatchObject({ ok: false, message: '无法连接后台' });
    expect(at.starred()).toEqual([false, false, false]);
  });
});

describe('选题标成写过了', () => {
  it('后台还没回话，手上那一行和条目页已经写着新的；没标成退回原来的（防：点完「已写」还写着未写，或者写着已写、其实没标上）', async () => {
    const at = await held();
    let reply: (result: Result<null>) => void = () => {};
    const done = atOnce(at.held, 'b', { op: 'status', id: 'b', state: 'written' }, () => new Promise<Result<null>>((resolve) => (reply = resolve)));
    expect(at.states()).toEqual(['unwritten', 'written', 'written']);
    reply({ ok: false, reason: 'failed', message: '这不是一个网址' } as Result<null>);
    await done;
    expect(at.states()).toEqual(['unwritten', 'unwritten', 'unwritten']);
  });

  it('日子和网址：标成哪一种写今天，还是原来那一种的日子不变；网址只有已写的留着；改回未写两样都没有', () => {
    const now = new Date('2026-12-23T09:00:00Z');
    const was: Idea = { state: 'written', at: '2026-12-01T00:00:00Z', url: 'https://example.com/a', due: '2026-12-20', late: null };
    const drawn = (change: Omit<Extract<KnowledgeChange, { op: 'status' }>, 'op' | 'id'>) => markOf({ op: 'status', id: 'b', ...change }, was, now)!.idea;
    expect(drawn({ state: 'written', url: 'https://example.com/b' })).toEqual({ ...was, url: 'https://example.com/b' });
    expect(drawn({ state: 'written', url: '还没写完' })).toEqual(was);
    expect(drawn({ state: 'written' })).toEqual({ ...was, url: null });
    expect(drawn({ state: 'passed' })).toEqual({ state: 'passed', at: now.toISOString(), url: null, due: was.due, late: null });
    expect(drawn({ state: 'unwritten' })).toEqual({ state: 'unwritten', at: null, url: null, due: was.due, late: null });
    expect(markOf({ op: 'remove', id: 'b' }, was, now)).toBeNull();
  });
});
