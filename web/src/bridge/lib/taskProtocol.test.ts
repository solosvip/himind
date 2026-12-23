// 侧栏底部的任务（第 1 段第 34 张工单）：后台说的正在整理、抓取失败的那几条网页读得懂（和列表一样的条目）；重新抓取回的是真的重抓了哪几条。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseItems } from './protocol';
import { parseRetried, parseTasks } from './taskProtocol';

const [one, two] = samples.lookup.items;

test('正在整理、抓取失败的各是哪几条：和列表里的条目同一种写法', () => {
  expect(parseTasks({ running: [one], failed: [two] })).toEqual({ running: parseItems({ items: [one] }), failed: parseItems({ items: [two] }) });
  expect(parseTasks({ running: [], failed: [] })).toEqual({ running: [], failed: [] });
});

test('少了一组、有一条写得不对，整个不认（防：侧栏底部写「1 条抓取失败」点开却是空的）', () => {
  expect(parseTasks({ running: [one] })).toBeNull();
  expect(parseTasks({ running: [{ ...one, id: 'x' }], failed: [] })).toBeNull();
});

test('重新抓取：回真的重抓了的那几条编号', () => {
  expect(parseRetried({ retried: [3, 7] })).toEqual([3, 7]);
  expect(parseRetried({ retried: ['3'] })).toBeNull();
  expect(parseRetried({})).toBeNull();
});
