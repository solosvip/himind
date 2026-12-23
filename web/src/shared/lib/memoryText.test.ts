import { expect, test } from 'vitest';
import { memoryQueuedText, memorySize, memoryWaitText, memoryYieldText } from './memoryText';

test('内存不够排着：提示条说谁在跑、谁排着；状态说在等谁（防：只写「排着」，以为坏了）', () => {
  expect(memoryQueuedText('建立索引', '转写')).toBe('可用内存不足，建立索引正在进行，转写已加入队列，稍后自动开始');
  expect(memoryWaitText('转写')).toBe('正在等待转写完成（可用内存不足，无法同时运行）');
});

test('按意思搜时后台让路（第 04 张）：提示条说谁先暂停、让搜索先用', () => {
  expect(memoryYieldText('转写')).toBe('可用内存不足，转写已暂停，搜索完成后自动继续');
});

test('约占多少内存：照后台给的字节写，整数不带小数点', () => {
  expect(memorySize(6_000_000_000)).toBe('6 GB');
  expect(memorySize(4_500_000_000)).toBe('4.5 GB');
});
