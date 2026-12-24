import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { flipSwipe } from './flipSwipe';

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout', 'performance'] });
});
afterEach(() => {
  vi.useRealTimers();
});

function make() {
  const flips: number[] = [];
  const swipe = flipSwipe((dir) => void flips.push(dir));
  const feed = (deltas: number[]) => {
    for (const deltaX of deltas) {
      swipe({ deltaX } as WheelEvent);
      vi.advanceTimersByTime(16);
    }
  };
  return { flips, feed };
}

it('一次划动不管划多远只翻一张，往哪边划往哪边翻', () => {
  const { flips, feed } = make();
  feed([20, 30, 40, 60, 80, 60, 40, 20, 10, 5, 2]);
  expect(flips).toEqual([1]);
  vi.advanceTimersByTime(400);
  feed([-30, -40, -50]);
  expect(flips).toEqual([1, -1]);
});

it('只碰了一下、没划够：不翻', () => {
  const { flips, feed } = make();
  feed([10, 20, 15]);
  expect(flips).toEqual([]);
});

it('惯性还没停手指又划一下：马上翻下一张（防：连着划要等惯性停）', () => {
  const { flips, feed } = make();
  feed([40, 60, 80, 40, 20, 10, 6, 4, 40, 60]);
  expect(flips).toEqual([1, 1]);
});
