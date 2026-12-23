import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { quicker, quickenPolls } from './quickPolls';

beforeEach(() => void vi.useFakeTimers());
afterEach(() => void vi.useRealTimers());

test('隔几秒问一次的走快十倍，最快 0.1 秒一次；本来就快的、十秒以上的不动', () => {
  expect([5000, 3000, 2000, 1000, 600].map(quicker)).toEqual([500, 300, 200, 100, 100]);
  expect([undefined, 0, 260, 60_000].map(quicker)).toEqual([undefined, 0, 260, 60_000]);
});

test('换上以后：还是同一件事一遍遍做，停得下来', () => {
  const page = { setInterval: globalThis.setInterval as unknown };
  quickenPolls(page);
  const asked: string[] = [];
  const every = page.setInterval as (run: (who: string) => void, ms: number, who: string) => ReturnType<typeof setInterval>;
  const timer = every((who) => void asked.push(who), 5000, '收件箱');
  vi.advanceTimersByTime(1600);
  expect(asked).toEqual(['收件箱', '收件箱', '收件箱']);
  clearInterval(timer);
  vi.advanceTimersByTime(5000);
  expect(asked).toHaveLength(3);
});
