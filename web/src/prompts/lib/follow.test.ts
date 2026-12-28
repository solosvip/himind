import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { Gathering, Result, ShellEvent } from '../../bridge';
import { showToast } from '../../parts';
import { follow } from './follow';

vi.mock('../../parts', () => ({ showToast: vi.fn() }));
const said = () => vi.mocked(showToast).mock.calls.map(([text]) => text);

/** 假的外框：每条整理到哪了摆在 runs 里，move 换一个、说这条变了 */
function shellWith() {
  const runs = new Map<number, Gathering>(), listeners = new Set<(event: ShellEvent) => void>();
  let online = true;
  const tell = (event: ShellEvent) => { for (const one of [...listeners]) one(event); };
  const prompts = {
    shown: async () => true,
    gather: async (id: number): Promise<Result<Gathering>> => ({ ok: true, value: runs.get(id)! }),
    gathering: vi.fn(async (id: number): Promise<Result<Gathering>> => {
      if (!online) return { ok: false, reason: 'offline', message: '无法连接后台' };
      const now = runs.get(id);
      return now ? { ok: true, value: now } : { ok: false, reason: 'gone', message: '没有整理过' };
    }),
  };
  const subscribe = (listener: (event: ShellEvent) => void) => {
    listeners.add(listener);
    return () => listeners.delete(listener);
  };
  const put = (id: number, phase: Gathering['phase'], over: Partial<Gathering> = {}) =>
    runs.set(id, { phase, made: 0, missed: 0, none: null, problem: null, ...over });
  return {
    shell: { prompts, subscribe }, listeners, prompts, put, tell,
    move: (id: number, phase: Gathering['phase'], over?: Partial<Gathering>) => { put(id, phase, over); tell({ type: 'changed', ids: [id] }); },
    forget: (id: number) => { runs.delete(id); tell({ type: 'changed', ids: [id] }); },
    connect: (on: boolean) => { online = on; tell({ type: 'agent', online: on } as ShellEvent); },
  };
}
const settled = () => vi.advanceTimersByTimeAsync(1);

beforeEach(() => { vi.useFakeTimers(); vi.mocked(showToast).mockClear(); });
afterEach(() => vi.useRealTimers());

test('跟到做完说一句，说完就不再听；别的收藏变了不去问', async () => {
  const { shell, put, move, prompts, listeners } = shellWith();
  put(1, 'waiting');
  follow(shell, [1]);
  await settled();
  move(1, 'finding');
  move(9, 'finding');
  await settled();
  expect(said()).toEqual([]);
  expect(prompts.gathering.mock.calls.every(([id]) => id === 1)).toBe(true);
  move(1, 'done', { made: 2 });
  await settled();
  expect(said()).toEqual(['已整理出 2 条提示词']);
  expect(listeners.size).toBe(0);
});

test('点完还没开始听就做完了的，照样说（防：模型回得快，右下角一声不吭）', async () => {
  const { shell, put } = shellWith();
  put(2, 'done', { made: 1 });
  follow(shell, [2]);
  await settled();
  expect(said()).toEqual(['已整理出 1 条提示词']);
});

test('几条一起的全有了结果才说，合成一句；半路删掉的不算', async () => {
  const { shell, put, move, forget } = shellWith();
  for (const id of [3, 4, 5]) put(id, 'waiting');
  follow(shell, [3, 4, 5]);
  await settled();
  move(3, 'done', { made: 2 });
  forget(4);
  await settled();
  expect(said()).toEqual([]);
  move(5, 'done', { made: 1 });
  await settled();
  expect(said()).toEqual(['已从 2 条收藏中整理出 3 条提示词']);
});

test('停下来等的说一声为什么，同一个原因只说一遍；后来做完了照样说', async () => {
  const { shell, put, move } = shellWith();
  put(6, 'waiting');
  follow(shell, [6]);
  await settled();
  const why = { problem: '模型繁忙，稍后自动继续' };
  move(6, 'waiting', why);
  await settled();
  move(6, 'finding', why);
  move(6, 'waiting', why);
  await settled();
  expect(said()).toEqual(['提示词尚未整理完成：模型繁忙，稍后自动继续']);
  move(6, 'done', { made: 1 });
  await settled();
  expect(said().at(-1)).toBe('已整理出 1 条提示词');
});

test('后台断了又连上，补问一回（防：断着的时候做完了，就再也不说了）', async () => {
  const { shell, put, connect } = shellWith();
  put(7, 'waiting');
  follow(shell, [7]);
  await settled();
  connect(false);
  put(7, 'done', { made: 1 });
  connect(true);
  await settled();
  expect(said()).toEqual(['已整理出 1 条提示词']);
});

test('又点了一回的归后点的那一批，只说一遍', async () => {
  const { shell, put, move, listeners } = shellWith();
  put(8, 'waiting');
  follow(shell, [8]);
  await settled();
  follow(shell, [8]);
  await settled();
  move(8, 'done', { made: 1 });
  await settled();
  expect(said()).toEqual(['已整理出 1 条提示词']);
  expect(listeners.size).toBe(0);
});
