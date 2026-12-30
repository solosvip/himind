import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { onNewDay } from './newDay';

const MINUTE = 60_000;
beforeEach(() => void vi.useFakeTimers({ now: new Date(2026, 10, 10, 23, 58, 30) }));
afterEach(() => void vi.useRealTimers());

it('过了零点叫一声，一天只一声；不听了就不再叫', () => {
  const told = vi.fn();
  const leave = onNewDay(told);
  vi.advanceTimersByTime(MINUTE);
  expect(told).toHaveBeenCalledTimes(0);
  vi.advanceTimersByTime(MINUTE);
  expect(told).toHaveBeenCalledTimes(1);
  vi.advanceTimersByTime(3 * 60 * MINUTE);
  expect(told).toHaveBeenCalledTimes(1);
  leave();
  vi.advanceTimersByTime(24 * 60 * MINUTE);
  expect(told).toHaveBeenCalledTimes(1);
  expect(vi.getTimerCount()).toBe(0);
});

it('电脑睡了一夜，醒来一分钟内看出来（防：钟定在零点，睡着时不走，「昨天」一直写着「今天」）', () => {
  const told = vi.fn();
  const leave = onNewDay(told);
  vi.setSystemTime(new Date(2026, 10, 12, 8, 0));
  vi.advanceTimersByTime(MINUTE);
  expect(told).toHaveBeenCalledTimes(1);
  leave();
});
