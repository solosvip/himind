// 「一次划动」的切分（新原型 划动.js、检查「一次划动共用」）：手指划的和惯性合成一次、静止 160ms 才结束、结束后冷却、惯性里能不能重新起一划。
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { oneSwipe, QUIET_MS, type SwipeEvent, type SwipeUse } from './oneSwipe';

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout', 'performance'] });
});
afterEach(() => {
  vi.useRealTimers();
});

/** 记下切分器叫了哪些；每一下都 use()（像窗口返回那样一划就用掉） */
function make(options: Partial<SwipeUse<string, SwipeEvent>> = {}) {
  const log: string[] = [];
  const swipe = oneSwipe<string, SwipeEvent>({
    restartDuringMomentum: false,
    cooldownAfterEnd: 300,
    beginGesture: () => 'g',
    onStart: (_, __, restarted) => log.push(restarted ? 'restart' : 'start'),
    onWheel: (_, __, mark) => {
      if (!mark.used()) mark.use();
    },
    onEnd: () => log.push('end'),
    ...options,
  });
  /** 每隔 16ms 来一下 */
  const feed = (deltas: number[]) => {
    for (const deltaX of deltas) {
      swipe({ deltaX });
      vi.advanceTimersByTime(16);
    }
  };
  return { log, swipe, feed };
}

describe('一次划动', () => {
  it('手指划的一串合成一次，最后一下以后静止 160ms 才结束', () => {
    const { log, feed } = make();
    feed([-20, -20, -20, -20]);
    expect(log).toEqual(['start']);
    vi.advanceTimersByTime(QUIET_MS - 16 - 1);
    expect(log).toEqual(['start']);
    vi.advanceTimersByTime(1);
    expect(log).toEqual(['start', 'end']);
  });

  it('不接管的不算一次（竖着滚、没有可退的）', () => {
    const { log, feed } = make({ beginGesture: () => null });
    feed([-20, -20]);
    vi.advanceTimersByTime(500);
    expect(log).toEqual([]);
  });

  it('结束后冷却：冷却里来的一下不起新的一划，过了冷却才起', () => {
    const { log, feed } = make();
    feed([-20, -20]);
    vi.advanceTimersByTime(QUIET_MS);
    expect(log).toEqual(['start', 'end']);
    vi.advanceTimersByTime(200);
    feed([-20]);
    expect(log).toEqual(['start', 'end']);
    vi.advanceTimersByTime(300);
    feed([-20]);
    expect(log).toEqual(['start', 'end', 'start']);
  });

  it('窗口返回：惯性里手指又划了一下也不另算一划（误触一次就退整页）', () => {
    const { log, feed } = make({ restartDuringMomentum: false });
    feed([-30, -20, -10, -4, -2, -30]);
    expect(log).toEqual(['start']);
  });

  it('看图翻页：用掉以后惯性减弱，手指又划了一下，算新的一划', () => {
    const { log, feed } = make({ restartDuringMomentum: true, cooldownAfterEnd: 0 });
    feed([-30, -20, -10, -4, -2]);
    expect(log).toEqual(['start']);
    feed([-30]);
    expect(log).toEqual(['start', 'restart']);
  });

  it('看图翻页：惯性还没减弱、或这一下太小，不算新的一划', () => {
    const { log, feed } = make({ restartDuringMomentum: true, cooldownAfterEnd: 0 });
    feed([-30, -25, -28]);
    feed([-6]);
    expect(log).toEqual(['start']);
  });

  it('看图翻页：翻到头了（canRestart 说不行），不再起', () => {
    const { log, feed } = make({ restartDuringMomentum: true, cooldownAfterEnd: 0, canRestart: () => false });
    feed([-30, -20, -10, -4, -2, -30]);
    expect(log).toEqual(['start']);
  });
});
