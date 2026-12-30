// 知识库里改的按 ⌘Z 撤：撤的是同一回；提示条撤过的不再撤；几回算一步的一起撤；撤不了的不挡着更早的。
import { afterEach, expect, test, vi } from 'vitest';
import type { Changed, KnowledgeChange, Result, Shell, WindowShell } from '../../bridge';
import { forgetUndo, recordUndo, undoCount, undoLatest } from '../../undo';
import { wordsOf } from './undoChange';
import { changeKnowledge } from './useKnowledge';

afterEach(forgetUndo);

let last = 0;
/** 只会改和撤的窗口：每改一回给一个新编号；answers 里写着撤哪一回时怎么回（没写的都撤成） */
function windowWith(answers: Record<string, Result<Changed>> = {}) {
  const undone: string[] = [], turns: string[] = [];
  const change = async (one: KnowledgeChange): Promise<Result<Changed>> => {
    if (one.op === 'undo') {
      undone.push(one.turn);
      if (answers[one.turn]) return answers[one.turn]!;
    }
    const turn = `r${(last += 1)}`;
    turns.push(turn);
    return { ok: true, value: { turn, topics: [], id: null, kept: null } };
  };
  const shell = { knowledge: { change, waiting: async () => ({ ok: false }), recent: async () => ({ ok: false }) }, subscribe: () => () => {} };
  return { shell: shell as unknown as WindowShell & Shell, undone, turns, answers };
}

const rename = (text: string): KnowledgeChange => ({ op: 'edit', id: 'n0000000001', field: 'name', text });

test('改了一样再按 ⌘Z：撤的就是那一回；一步步往回撤，收藏那边的也在同一串里', async () => {
  const { shell, undone, turns } = windowWith();
  await changeKnowledge(shell, rename('手冲'));
  recordUndo({ label: '标星「a」', items: [1], steps: [7] });
  await changeKnowledge(shell, rename('手冲咖啡'));
  expect(await undoLatest(shell)).toMatchObject({ ok: true, entry: { label: '改名为「手冲咖啡」' }, note: '' });
  expect(undone).toEqual([turns[1]]);
  const star = await undoLatest({ ...shell, undo: async () => ({ ok: true, value: { changed: [1], categories: false } }) } as unknown as Shell);
  expect(star?.entry.label).toBe('标星「a」');
  expect((await undoLatest(shell))?.entry.label).toBe('改名为「手冲」');
  expect(await undoLatest(shell)).toBeNull();
});

test('提示条、更新记录里撤过的，⌘Z 不再撤；⌘Z 撤过的，提示条上再点什么都不发（防：同一回撤两遍，说「已经撤回」）', async () => {
  const { shell, undone } = windowWith();
  const first = await changeKnowledge(shell, rename('手冲')), second = await changeKnowledge(shell, rename('手冲咖啡'));
  if (!first.ok || !second.ok) throw new Error('没改成');
  await changeKnowledge(shell, { op: 'undo', turn: second.value.turn });
  expect(undoCount()).toBe(1);
  expect((await undoLatest(shell))?.entry.label).toBe('改名为「手冲」');
  expect(await changeKnowledge(shell, { op: 'undo', turn: first.value.turn })).toMatchObject({ ok: true });
  expect(undone).toEqual([second.value.turn, first.value.turn]);
});

test('点一下改了几回的算一步：倒着一起撤，页面自己要收拾的跟着做', async () => {
  const { shell, undone, turns } = windowWith();
  const onBack = vi.fn();
  const made = await changeKnowledge(shell, { op: 'create', kind: 'paragraph', to: 'n0000000001', text: '先磨细' }, { onBack });
  if (!made.ok) throw new Error('没改成');
  await changeKnowledge(shell, { op: 'order', ids: ['p1', 'p2'] }, { with: made.value.turn });
  expect(undoCount()).toBe(1);
  expect((await undoLatest(shell))?.entry.label).toBe('添加一段');
  expect(undone).toEqual([turns[1], turns[0]]);
  expect(onBack).toHaveBeenCalledOnce();
});

test('后来又改动过、撤不了的：说为什么，不留着挡住更早的一步；连不上后台的留着，连上了能再撤', async () => {
  const { shell, turns, answers } = windowWith();
  await changeKnowledge(shell, rename('手冲'));
  await changeKnowledge(shell, rename('手冲咖啡'));
  answers[turns[1]!] = { ok: false, reason: 'failed', message: '后面的更新改动了同样的内容，请先撤回后面的更新' };
  expect(await undoLatest(shell)).toMatchObject({ ok: false, message: '后面的更新改动了同样的内容，请先撤回后面的更新' });
  answers[turns[0]!] = { ok: false, reason: 'offline', message: '' };
  expect(await undoLatest(shell)).toMatchObject({ ok: false, message: '无法连接后台' });
  delete answers[turns[0]!];
  expect((await undoLatest(shell))?.entry.label).toBe('改名为「手冲」');
});

test('撤回时有几处后来又改过、没有动：接着说一句', async () => {
  const { shell, turns, answers } = windowWith();
  await changeKnowledge(shell, rename('手冲'));
  answers[turns[0]!] = { ok: true, value: { turn: 'r99', topics: [], id: null, kept: ['n0000000002'] } };
  expect(await undoLatest(shell)).toMatchObject({ ok: true, note: '之后改过的内容保持不变' });
});

test('提示条上怎么说：认得出名字的写名字，认不出的说是哪种', () => {
  const said = (change: KnowledgeChange) => wordsOf(change, (id) => ({ n0000000001: '手冲发酸怎么调，从研磨开始一样样试', n0000000002: '冲煮' })[id]);
  expect(said({ op: 'move', ids: ['n0000000001'], to: 'n0000000002' })).toBe('移动「手冲发酸怎么调，从研磨开…」');
  expect(said({ op: 'move', ids: ['s0000000001'], to: 'n0000000002', page: 'n0000000001' })).toBe('移动一句');
  expect(said({ op: 'move', ids: ['n0000000009'], to: 'n0000000002' })).toBe('移动一页');
  expect(said({ op: 'move', ids: ['n0000000001', 'n0000000002'], to: 'n0000000003' })).toBe('移动 2 页');
  expect(said({ op: 'place', id: 'w0000000001', to: 'n0000000002' })).toBe('归入「冲煮」');
  expect(said({ op: 'remove', id: 'e0000000001' })).toBe('移出知识库');
  expect(said({ op: 'remove', id: 'p0000000001' })).toBe('删除一段');
  expect(said({ op: 'star', id: 'n0000000002', on: false })).toBe('取消星标「冲煮」');
});
