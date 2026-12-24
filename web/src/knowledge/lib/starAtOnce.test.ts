import { describe, expect, it, vi } from 'vitest';
import type { Entry, EntryList, EntryRow, Result } from '../../bridge';
import { createAsk } from './asked';
import { createPages } from './entryPages';
import { starAtOnce } from './starAtOnce';

const shell = () => ({ subscribe: (() => () => {}) as never });
const direction = { id: 'd0000000004', name: '选题' } as EntryList['direction'];
const rows = ['a', 'b'].map((id) => ({ id, starred: false }) as EntryRow);

/** 一份两行的列表和其中一行的条目页 */
async function held() {
  const pages = createPages(shell(), async () => ({ ok: true, value: { direction, offset: 0, total: 2, rows } as unknown as EntryList }), false);
  const entry = createAsk(shell(), async () => ({ ok: true, value: { id: 'b', starred: false } as Entry }) as Result<Entry>);
  await vi.waitFor(() => expect([pages.get().phase, entry.get().phase]).toEqual(['ready', 'ready']));
  const starred = () => {
    const list = pages.get();
    const page = entry.get();
    if (list.phase !== 'ready' || page.phase !== 'ready') return null;
    return [...list.value.sections[0]!.rows.map((row) => row.starred), page.value.starred];
  };
  return { held: { entry, lists: [pages] }, starred };
}

describe('标星', () => {
  it('后台还没回话，手上那一行和条目页已经换了，别的行不动（防点了星要等一下才亮）', async () => {
    const at = await held();
    let reply: (result: Result<null>) => void = () => {};
    const done = starAtOnce(at.held, 'b', true, () => new Promise<Result<null>>((resolve) => (reply = resolve)));
    expect(at.starred()).toEqual([false, true, true]);
    reply({ ok: true, value: null });
    await done;
    expect(at.starred()).toEqual([false, true, true]);
  });

  it('没改成：退回原样，原因交回去（防界面上亮着、其实没标上）', async () => {
    const at = await held();
    const done = await starAtOnce(at.held, 'b', true, async () => ({ ok: false, reason: 'offline', message: '无法连接后台' }) as Result<null>);
    expect(done).toMatchObject({ ok: false, message: '无法连接后台' });
    expect(at.starred()).toEqual([false, false, false]);
  });
});
