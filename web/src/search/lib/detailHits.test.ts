// 详情里搜到的词在一段字里的位置（待定第 44 张第二块）：标黄、滚到第一处都照它
import { expect, test } from 'vitest';
import { hitSpans } from './detailHits';

test('每一处的起止；英文不分大小写；几个词都标；没搜的词不标', () => {
  expect(hitSpans('用 Claude 写，claude code 也行', ['claude'])).toEqual([[2, 8], [11, 17]]);
  expect(hitSpans('提示词工程 Prompt', ['提示词', 'prompt'])).toEqual([[0, 3], [6, 12]]);
  expect(hitSpans('今天天气', ['claude'])).toEqual([]);
  expect(hitSpans('今天天气', [])).toEqual([]);
});
