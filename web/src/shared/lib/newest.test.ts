import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { newest } from './newest';

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout', 'setInterval', 'clearInterval', 'performance'] });
});
afterEach(() => {
  vi.useRealTimers();
});

/** 隔 every 问一回、每回 slow 才回来，过 total 看画过哪几回的 */
function polling({ every, slow, total }: { every: number; slow: number; total: number }) {
  const one = newest();
  const shown: number[] = [];
  let inFlight = 0;
  let most = 0;
  const timer = setInterval(() => {
    if (one.waiting()) return;
    const mine = one.ask();
    most = Math.max(most, ++inFlight);
    setTimeout(() => {
      inFlight--;
      if (one.take(mine, true)) shown.push(mine);
    }, slow);
  }, every);
  vi.advanceTimersByTime(total);
  clearInterval(timer);
  return { shown, most };
}

describe('隔一会儿问一次后台', () => {
  it('后台回得比间隔还慢：每一回都算数，页面一直有新的（防：每回都被下一回作废，永远停在旧的）', () => {
    const { shown, most } = polling({ every: 100, slow: 250, total: 1000 });
    expect(shown).toEqual([1, 2, 3]);
    expect(most).toBe(1);
  });

  it('有一回一直不回：过了十秒当它丢了，再问（防：丢了一回以后再也不问）', () => {
    const one = newest();
    one.ask();
    vi.advanceTimersByTime(9_999);
    expect(one.waiting()).toBe(true);
    vi.advanceTimersByTime(1);
    expect(one.waiting()).toBe(false);
  });
});

describe('几回同时在路上', () => {
  it('晚回来的旧回话不盖掉新的（防：刚移出去的又冒出来）', () => {
    const one = newest();
    const [first, second] = [one.ask(), one.ask()];
    expect(one.take(second, true)).toBe(true);
    expect(one.take(first, true)).toBe(false);
  });

  it('先问的先回来：先画上，后面的到了再换（防：有动静就作废在路上的，忙的时候一直不更新）', () => {
    const one = newest();
    const [first, second] = [one.ask(), one.ask()];
    expect(one.take(first, true)).toBe(true);
    expect(one.waiting()).toBe(true);
    expect(one.take(second, true)).toBe(true);
    expect(one.waiting()).toBe(false);
  });

  it('没要到的只认最近一回（防：后台刚重开，早先问的那回报错把页面闪成读不到）', () => {
    const one = newest();
    const [first, second] = [one.ask(), one.ask()];
    expect(one.take(first, false)).toBe(false);
    expect(one.take(second, false)).toBe(true);
  });

  it('自己改过以后，改之前问的都不算（防：开关刚拨过去又弹回来）', () => {
    const one = newest();
    const before = one.ask();
    one.skip();
    expect(one.waiting()).toBe(false);
    expect(one.take(before, true)).toBe(false);
    expect(one.take(one.ask(), true)).toBe(true);
  });
});
