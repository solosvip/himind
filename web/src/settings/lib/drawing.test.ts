// 图片生成模型（GitHub这条线第 09 张）：价钱只替用户填官方接口的，比例不对的说裁哪边。
import { expect, test } from 'vitest';
import { cropNote, officialPrice, priceTail, readPrice } from './drawing';

test('官方接口的价钱认得出；中转站的、没见过的模型不替用户填', () => {
  expect(officialPrice('https://api.openai.com/v1', 'gpt-image-2.6-flare')).toEqual({ price: 0.24, maker: 'OpenAI' });
  expect(officialPrice(' https://api.openai.com/v1 ', 'gpt-image-2.5-sunburst')?.price).toBe(0.07);
  // 防：2.5、2.6 被当成 2
  expect(officialPrice('https://api.openai.com/v1', 'gpt-image-2')?.price).toBe(0.29);
  expect(officialPrice('https://api.openai.com/v1', 'gpt-image-2.9')).toBeNull();
  expect(officialPrice('https://generativelanguage.googleapis.com/v1beta/openai', 'gemini-3-pro-image')).toEqual({ price: 0.95, maker: 'Google' });
  // 防：中转站卖同一个模型，价钱不一样，写着官方的价
  expect(officialPrice('https://relay.example.com/v1', 'gpt-image-2.6-flare')).toBeNull();
  expect(officialPrice('', 'gpt-image-2')).toBeNull();
});

test('填的价钱：空着不写，不是价钱的说得出', () => {
  expect(readPrice(' ')).toBeUndefined();
  expect(readPrice('0.3')).toBe(0.3);
  expect(readPrice('0')).toBe(0);
  for (const bad of ['三毛', '-1', '1001', '0.3 元']) expect(readPrice(bad)).toBeNull();
  expect(priceTail(0.24)).toBe('（约 0.24 元）');
  expect(priceTail(undefined)).toBe('');
});

test('不是 2:1 的说清裁哪边；差几个像素的不说', () => {
  expect(cropNote({ width: 1536, height: 768 })).toBeNull();
  expect(cropNote({ width: 1774, height: 887 })).toBeNull();
  expect(cropNote({ width: 1376, height: 768 })).toBe('画面比例为 16:9，用作封面时会裁去上下边缘');
  expect(cropNote({ width: 1536, height: 1024 })).toBe('画面比例为 3:2，用作封面时会裁去上下边缘');
  expect(cropNote({ width: 1584, height: 672 })).toBe('画面比例为 21:9，用作封面时会裁去左右边缘');
  expect(cropNote({ width: 1000, height: 830 })).toBe('画面比例为 1000×830，用作封面时会裁去上下边缘');
});
