import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { createPace, type Job } from './pace';

beforeEach(() => void vi.useFakeTimers());
afterEach(() => void vi.useRealTimers());

/** 三步的活：每走一步记下来 */
function threeSteps(rush: boolean) {
  const { controls, later } = createPace(rush);
  const seen: number[] = [];
  const go = (n: number): unknown => later('transcribe', () => {
    seen.push(n);
    if (n < 3) go(n + 1);
  });
  return { controls, later, seen, start: () => go(1) };
}

test('平时隔一会儿自己走；?rush 时一步不等，走到底', () => {
  const slow = threeSteps(false);
  slow.start();
  vi.advanceTimersByTime(399);
  expect(slow.seen).toEqual([]);
  vi.advanceTimersByTime(1);
  expect(slow.seen).toEqual([1]);
  vi.advanceTimersByTime(800);
  expect(slow.seen).toEqual([1, 2, 3]);

  const rushed = threeSteps(true);
  rushed.start();
  vi.advanceTimersByTime(20);
  expect(rushed.seen).toEqual([1, 2, 3]);
});

test('停住了多久都不走；放一步走一步；放开走到底', () => {
  const { controls, seen, start } = threeSteps(true);
  controls.hold('transcribe');
  start();
  vi.advanceTimersByTime(60_000);
  expect(seen).toEqual([]);
  controls.step('transcribe');
  vi.advanceTimersByTime(60_000);
  expect(seen).toEqual([1]);
  controls.release('transcribe');
  vi.advanceTimersByTime(10);
  expect(seen).toEqual([1, 2, 3]);
});

test('已经在数着的那一步，数到之前停住也停得下；还没走到就先放的那一步，走到了直接过', () => {
  const late = threeSteps(false);
  late.start();
  vi.advanceTimersByTime(200);
  late.controls.hold('transcribe');
  vi.advanceTimersByTime(60_000);
  expect(late.seen).toEqual([]);

  const early = threeSteps(false);
  early.controls.hold('transcribe');
  early.controls.step('transcribe');
  early.start();
  vi.advanceTimersByTime(60_000);
  expect(early.seen).toEqual([1]);
});

test('停住一个活不碍着别的；取消了的不做，也不占掉放的那一步', () => {
  const { controls, later } = createPace(true);
  const seen: string[] = [];
  controls.hold('mediaFiles');
  later('translate', () => seen.push('翻译'));
  const cancel = later('mediaFiles', () => seen.push('取消了的下载'));
  later('mediaFiles', () => seen.push('下载'));
  vi.advanceTimersByTime(10);
  expect(seen).toEqual(['翻译']);
  cancel();
  controls.step('mediaFiles');
  expect(seen).toEqual(['翻译', '下载']);
});

test('名字写错了、没停住就放一步，当场报错', () => {
  const { controls } = createPace(true);
  expect(() => controls.hold('transcrbe' as Job)).toThrow('没有叫「transcrbe」的活');
  expect(() => controls.step('export')).toThrow('没停住');
  controls.hold('/v1/backup/history');
  controls.step('/v1/backup/history');
  expect([controls.held('/v1/backup/history'), controls.held('export')]).toEqual([true, false]);
});
