import { describe, expect, it, vi } from 'vitest';
import type { Result, Shell } from '../../bridge';
import { createAsk } from './asked';

type Listener = Parameters<Shell['subscribe']>[0];

/** 一个假后台：每要一回记下来，什么时候回、回什么由检查说了算 */
function backend() {
  const waiting: ((result: Result<number>) => void)[] = [];
  let listener: Listener = () => {};
  return {
    shell: { subscribe: (one: Listener) => ((listener = one), () => {}) },
    ask: () => new Promise<Result<number>>((resolve) => waiting.push(resolve)),
    asks: () => waiting.length,
    async reply(i: number, result: Result<number>) {
      waiting[i]!(result);
      await Promise.resolve();
    },
    say: (event: Parameters<Listener>[0]) => listener(event),
  };
}

const ok = (value: number): Result<number> => ({ ok: true, value });
const gone: Result<number> = { ok: false, reason: 'offline', message: '无法连接后台' };

describe('要一份知识库数据', () => {
  it('先是「正在要」，回来了就是那一份，听着的人知道了', async () => {
    const back = backend();
    const asked = createAsk(back.shell, back.ask);
    let told = 0;
    asked.subscribe(() => told++);
    expect(asked.get()).toEqual({ phase: 'loading' });
    await back.reply(0, ok(1));
    expect(asked.get()).toEqual({ phase: 'ready', value: 1 });
    expect(told).toBe(1);
  });

  it('知识库变了、后台重新连上：再要一回', async () => {
    const back = backend();
    createAsk(back.shell, back.ask).subscribe(() => {});
    back.say({ type: 'kb' });
    expect(back.asks()).toBe(2);
    back.say({ type: 'agent', online: true });
    expect(back.asks()).toBe(2);
    back.say({ type: 'agent', online: false });
    back.say({ type: 'agent', online: true });
    expect(back.asks()).toBe(3);
  });

  it('只是拆解进度变了的不重取；混着别的号、没带号的照取（防：一边拆一边看树，一分钟重取好几回）', () => {
    const back = backend();
    createAsk(back.shell, back.ask).subscribe(() => {});
    back.say({ type: 'kb', ids: ['j0000000012'] });
    expect(back.asks()).toBe(1);
    back.say({ type: 'kb', ids: ['j0000000012', 'e0000000003'] });
    expect(back.asks()).toBe(2);
    back.say({ type: 'kb', ids: [] });
    expect(back.asks()).toBe(3);
  });

  it('没有页面在看的那一份：变了先记着，有人看了才要（防：翻过几十页以后改一下几十份一起要）', async () => {
    const back = backend();
    const asked = createAsk(back.shell, back.ask);
    const leave = asked.subscribe(() => {});
    await back.reply(0, ok(1));
    leave();
    back.say({ type: 'kb' });
    back.say({ type: 'kb' });
    expect(back.asks()).toBe(1);
    asked.subscribe(() => {});
    expect(back.asks()).toBe(2);
    expect(asked.get()).toEqual({ phase: 'ready', value: 1 });
  });

  it('早先那一回来得晚，不盖掉后来的', async () => {
    const back = backend();
    const asked = createAsk(back.shell, back.ask);
    asked.subscribe(() => {});
    back.say({ type: 'kb' });
    await back.reply(1, ok(2));
    await back.reply(0, ok(1));
    expect(asked.get()).toEqual({ phase: 'ready', value: 2 });
  });

  it('要到过以后再没要到：留着上次的', async () => {
    const back = backend();
    const asked = createAsk(back.shell, back.ask);
    await back.reply(0, ok(1));
    asked.again();
    await back.reply(1, gone);
    expect(asked.get()).toEqual({ phase: 'ready', value: 1 });
  });

  it('一次都没要到：说没要到；再试时回到「正在要」', async () => {
    const back = backend();
    const asked = createAsk(back.shell, back.ask);
    await back.reply(0, gone);
    expect(asked.get()).toEqual({ phase: 'failed', offline: true, message: '无法连接后台' });
    asked.again();
    expect(asked.get()).toEqual({ phase: 'loading' });
  });

  it('窗口一直开着，过了零点：在看的重新要一回，没在看的有人看了才要（防：昨天就该写「可能已过时」的选题，今天看还没写）', async () => {
    vi.resetModules();
    vi.useFakeTimers({ now: new Date(2026, 10, 10, 23, 59, 30) });
    const { createAsk: create } = await import('./asked');
    const seen = backend(), closed = backend();
    create(seen.shell, seen.ask).subscribe(() => {});
    const later = create(closed.shell, closed.ask);
    vi.advanceTimersByTime(60_000);
    expect([seen.asks(), closed.asks()]).toEqual([2, 1]);
    later.subscribe(() => {});
    expect(closed.asks()).toBe(2);
    vi.useRealTimers();
  });
});
