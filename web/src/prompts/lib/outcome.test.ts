import { expect, test } from 'vitest';
import type { Gathering } from '../../bridge';
import { heldText, outcome } from './outcome';

const done = (made: number, over: Partial<Gathering> = {}): Gathering => ({ phase: 'done', made, missed: 0, none: null, problem: null, ...over });
const failed = (problem: string | null): Gathering => ({ phase: 'failed', made: 0, missed: 0, none: null, problem });

test('一条的：整理出几条；没有的写为什么；没成的写原因，句号不留在中间', () => {
  expect(outcome([done(3)])).toEqual({ text: '已整理出 3 条提示词', icon: 'check' });
  expect(outcome([done(2, { missed: 1 })]).text).toBe('已整理出 2 条提示词；另有 1 条与原文不一致，未保存');
  expect(outcome([done(0, { none: '只讲了思路，没有给出全文。' })])).toEqual({ text: '未找到可直接复制的提示词：只讲了思路，没有给出全文', icon: 'info' });
  expect(outcome([done(0)]).text).toBe('未找到可直接复制的提示词');
  expect(outcome([failed('密钥不正确')])).toEqual({ text: '提示词整理失败：密钥不正确', icon: 'alert' });
  expect(outcome([failed(null)]).text).toBe('提示词整理失败');
});

test('几条一起的合成一句：一共整理出几条、几条没成（防：选了四十条，右下角连着弹四十句）', () => {
  expect(outcome([done(3), done(1), done(0, { none: '只讲了思路' })])).toEqual({ text: '已从 3 条收藏中整理出 4 条提示词', icon: 'check' });
  expect(outcome([done(3), failed('模型的回复不符合要求')])).toEqual({
    text: '已从 2 条收藏中整理出 3 条提示词；1 条收藏整理失败：模型的回复不符合要求', icon: 'alert',
  });
  expect(outcome([done(0), done(0)])).toEqual({ text: '2 条收藏中未找到可直接复制的提示词', icon: 'info' });
  expect(outcome([failed('密钥不正确'), failed('密钥不正确')])).toEqual({ text: '2 条收藏的提示词整理失败：密钥不正确', icon: 'alert' });
});

test('停下来等的：原因照后台的写', () => {
  expect(heldText('模型繁忙，稍后自动继续')).toBe('提示词尚未整理完成：模型繁忙，稍后自动继续');
});
