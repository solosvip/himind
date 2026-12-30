import { afterEach, beforeEach, describe, expect, test, vi } from 'vitest';
import type { AssistantLine, ShellEvent } from '../../bridge';
import { createTalkData, running } from './talkData';

const line = (id: number, state: AssistantLine['state'], answer = ''): AssistantLine => ({
  id, said: `第 ${id} 句`, askedAt: new Date(0), state, answer, problem: null, quote: null, doing: null, refs: [], undo: null,
});
const ok = <T,>(value: T) => ({ ok: true as const, value });

function desk() {
  const store = { lines: [] as AssistantLine[], peeks: 0, said: [] as unknown[][] }, listeners: ((event: ShellEvent) => void)[] = [];
  const data = createTalkData({
    subscribe: (listener: (event: ShellEvent) => void) => { listeners.push(listener); return () => {}; },
    assistant: {
      lines: async () => ok([...store.lines]),
      line: async (id: number) => { store.peeks++; return ok(store.lines.find((one) => one.id === id)!); },
      say: async (...said: unknown[]) => { store.said.push(said); store.lines.push(line(store.lines.length + 1, 'running')); return ok(store.lines.at(-1)!); },
      stop: async () => {
        store.lines = store.lines.map((one) => (one.state === 'running' ? { ...one, state: 'stopped' as const } : one));
        return ok([...store.lines]);
      },
      fresh: async () => { store.lines = []; return ok([]); },
      past: async () => ok([{ id: 3, said: '旧的', at: new Date(0) }]),
      undo: async (id: number) => {
        store.lines = store.lines.map((one) => (one.id === id ? { ...one, undo: 'done' as const } : one));
        return ok([...store.lines]);
      },
      reopen: async () => { store.lines = [line(30, 'done', '旧的答')]; return ok([...store.lines]); },
    },
  });
  const push = async (event: ShellEvent) => { listeners.forEach((one) => one(event)); await vi.advanceTimersByTimeAsync(0); };
  return { store, data, push };
}

beforeEach(() => void vi.useFakeTimers());
afterEach(() => void vi.useRealTimers());

describe('和助手说过的话', () => {
  test('说一句：正在答的隔一会儿看一眼写到哪了，答完说一声是在哪儿说的，之后不再问', async () => {
    const { store, data } = desk(), ended: string[] = [];
    data.onEnd((one, spot) => ended.push(`${one.answer}@${spot}`));
    await data.say('第 1 句', {}, 'X|7');
    expect(running(data.get())?.id).toBe(1);
    store.lines[0] = line(1, 'running', '写到一半');
    await vi.advanceTimersByTimeAsync(600);
    expect(data.get().lines[0]!.answer).toBe('写到一半');
    store.lines[0] = line(1, 'done', '答完了');
    await vi.advanceTimersByTimeAsync(600);
    expect(ended).toEqual(['答完了@X|7']);
    expect(data.get().fresh).toBe(1);
    const { peeks } = store;
    await vi.advanceTimersByTimeAsync(5000);
    expect(store.peeks, '防：答完了还一直问').toBe(peeks);
  });

  test('带着标注说的，原样交过去', async () => {
    const { store, data } = desk(), notes = [{ row: 81, title: '纸船', text: '放进折纸' }];
    await data.say('', { edit: 8 }, 'b8|', notes);
    expect(store.said).toEqual([['', { edit: 8 }, notes]]);
  });

  test('开始写报告时说一声是哪一份、在哪儿说的，只说一回；窗口一开就在写的不算（防：退到别处又被拽回去）', async () => {
    const { store, data, push } = desk(), wrote: string[] = [], doing = { kind: 'write' as const, what: '纸船怎么折', report: 4 };
    data.start();
    data.onWrite((one, spot) => wrote.push(`${one.doing!.report}@${spot}`));
    store.lines = [{ ...line(1, 'running'), doing }];
    await push({ type: 'agent', online: true } as ShellEvent);
    expect(wrote).toEqual([]);
    store.lines = [];
    await data.renew();
    await data.say('写一份', {}, 'X|');
    store.lines[0] = { ...line(1, 'running'), doing };
    await vi.advanceTimersByTimeAsync(600);
    store.lines[0] = { ...line(1, 'running'), doing: { ...doing, kind: 'check' } };
    await vi.advanceTimersByTimeAsync(1200);
    expect(wrote).toEqual(['4@X|']);
  });

  test('开始归一遍类也说一声，看到第几条往下走时不再说', async () => {
    const { store, data } = desk(), began: string[] = [];
    const doing = (seen: number) => ({ kind: 'sort' as const, what: '整理尚未归类的', report: null, sort: { edit: 7, seen, total: 40 } });
    data.onWrite((one, spot) => began.push(`${one.doing!.sort!.edit}@${spot}`));
    await data.say('把没分类的归一下', {}, 'X|');
    for (const seen of [0, 24, 40]) {
      store.lines[0] = { ...line(1, 'running'), doing: doing(seen) };
      await vi.advanceTimersByTimeAsync(600);
    }
    expect(began).toEqual(['7@X|']);
  });

  test('撤掉一句改的：那一句记着撤过了，不算又答完一句（防：撤一下，页面又被拽到报告那儿）', async () => {
    const { store, data, push } = desk(), ended: number[] = [];
    store.lines = [{ ...line(1, 'done', '改好了这一段。'), undo: 'can' }, line(2, 'done')];
    data.start();
    data.onEnd((one) => ended.push(one.id));
    await push({ type: 'assistant' });
    expect((await data.undo(1)).ok).toBe(true);
    expect([data.get().lines.map((one) => one.undo), ended, data.get().fresh]).toEqual([['done', null], [], null]);
  });

  test('推送和看一眼都看到答完了：只说一回（防：打开那条以后又被拽回去一次）', async () => {
    const { store, data, push } = desk(), ended: number[] = [];
    data.start();
    data.onEnd((one) => ended.push(one.id));
    await data.say('第 1 句', {}, '');
    store.lines[0] = line(1, 'done', '答完了');
    await push({ type: 'assistant' });
    await vi.advanceTimersByTimeAsync(2000);
    expect(ended).toEqual([1]);
    data.seen();
    expect(data.get().fresh).toBeNull();
  });

  test('窗口一开就在的旧话不算刚答完；没变的还是同一份（防：开着窗口隔一会儿整段重画）', async () => {
    const { store, data, push } = desk(), ended: number[] = [];
    store.lines = [line(1, 'done', '昨天的')];
    data.start();
    data.onEnd((one) => ended.push(one.id));
    await push({ type: 'agent', online: true } as ShellEvent);
    const { lines, fresh } = data.get();
    expect([lines.length, fresh, ended.length]).toEqual([1, null, 0]);
    await push({ type: 'assistant' });
    expect(data.get().lines).toBe(lines);
  });

  test('新对话：清空，收起来的那段列得出；点它接着说', async () => {
    const { data } = desk();
    await data.say('第 1 句', {}, '');
    await data.stop();
    expect(data.get().lines[0]!.state).toBe('stopped');
    await data.renew();
    expect(data.get()).toMatchObject({ lines: [], past: [{ id: 3 }], fresh: null });
    await data.reopen(3);
    expect(data.get().lines.map((one) => one.answer)).toEqual(['旧的答']);
  });
});
