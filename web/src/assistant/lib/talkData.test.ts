import { afterEach, beforeEach, describe, expect, test, vi } from 'vitest';
import type { AssistantLine, ShellEvent } from '../../bridge';
import { createTalkData, running } from './talkData';

const line = (id: number, state: AssistantLine['state'], answer = ''): AssistantLine => ({
  id, said: `第 ${id} 句`, askedAt: new Date(0), state, answer, problem: null, quote: null, doing: null, refs: [],
});
const ok = <T,>(value: T) => ({ ok: true as const, value });

function desk() {
  const store = { lines: [] as AssistantLine[], peeks: 0 }, listeners: ((event: ShellEvent) => void)[] = [];
  const data = createTalkData({
    subscribe: (listener: (event: ShellEvent) => void) => { listeners.push(listener); return () => {}; },
    assistant: {
      lines: async () => ok([...store.lines]),
      line: async (id: number) => { store.peeks++; return ok(store.lines.find((one) => one.id === id)!); },
      say: async () => { store.lines.push(line(store.lines.length + 1, 'running')); return ok(store.lines.at(-1)!); },
      stop: async () => {
        store.lines = store.lines.map((one) => (one.state === 'running' ? { ...one, state: 'stopped' as const } : one));
        return ok([...store.lines]);
      },
      fresh: async () => { store.lines = []; return ok([]); },
      past: async () => ok([{ id: 3, said: '旧的', at: new Date(0) }]),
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
