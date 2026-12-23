// 文字稿跟着放到哪亮：放到第几秒时亮哪一句、YouTube 报来的时间怎么传。本机 <video> 那一份要真浏览器，在网页检查里看（transcriptFollow.sh）
import { expect, test } from 'vitest';
import { manualClock, nowSegment } from './playClock';

const starts = [0, 4, 11, 14];

test('亮开始时间不晚于现在的最后一句；还没放过不亮', () => {
  expect(nowSegment(starts, null)).toBe(null);
  expect(nowSegment(starts, 0)).toBe(0);
  expect(nowSegment(starts, 3.8)).toBe(0);
  expect(nowSegment(starts, 4)).toBe(1);
  expect(nowSegment(starts, 13)).toBe(2);
  expect(nowSegment(starts, 300)).toBe(3); // 防：最后一句说完以后（片尾没人说话）一句都不亮
});

test('跳到一句开头、播放器落在它前面一点点，也算到了这一句（防：点了 00:11 亮的是上一句）', () => {
  expect(nowSegment(starts, 10.95)).toBe(2);
  expect(nowSegment(starts, 10.8)).toBe(1);
});

test('第一句不从 0 秒开始：开头那几秒一句都不亮', () => {
  expect(nowSegment([2.5, 6], 1)).toBe(null);
  expect(nowSegment([2.5, 6], 2.5)).toBe(0);
  expect(nowSegment([], 5)).toBe(null);
});

test('告诉它的时间变了才叫一下，取消以后不再叫', () => {
  const clock = manualClock();
  const heard: (number | null)[] = [];
  const stop = clock.subscribe(() => heard.push(clock.read()));
  expect(clock.read()).toBe(null);
  clock.set(1.25);
  clock.set(1.25); // 防：一样的时间也叫，文字稿白白重画
  clock.set(null);
  stop();
  clock.set(3);
  expect(heard).toEqual([1.25, null]);
  expect(clock.read()).toBe(3);
});
