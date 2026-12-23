import { expect, test } from 'vitest';
import { queuedText } from './transcribeItems';

test('多选「转写」的提示条：排上几个、跳过几个转过的；都转过了、没有视频各说清', () => {
  expect(queuedText(3, 4, 0)).toBe('已将 4 个视频加入转写队列，完成后可在详情中查看');
  expect(queuedText(3, 2, 1)).toBe('已将 2 个视频加入转写队列；1 个此前已完成，已跳过');
  expect(queuedText(3, 0, 2)).toBe('所选内容中的视频均已转写');
  expect(queuedText(1, 0, 0)).toBe('此内容中没有可转写的视频');
});

test('本机模型因为内存不够要等（本地模型统一管理第 03 张）：提示条说谁在跑、排上几个，它做完就接着做', () => {
  expect(queuedText(2, 2, 0, '建立索引')).toBe('可用内存不足，建立索引正在进行，2 个视频转写已加入队列，稍后自动开始');
  expect(queuedText(2, 1, 1, '建立索引')).toBe('可用内存不足，建立索引正在进行，1 个视频转写已加入队列，稍后自动开始；1 个此前已完成，已跳过');
  expect(queuedText(1, 0, 1, '建立索引')).toBe('此内容中的视频均已转写');
});
