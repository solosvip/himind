import { expect, test } from 'vitest';
import { nameMatches } from './nameMatches';

test('小面板里打字筛：不分大小写，前后空白不算，空着的全留', () => {
  expect(nameMatches('AI 工具', 'ai')).toBe(true);
  expect(nameMatches('AI 工具', ' 工具 ')).toBe(true);
  expect(nameMatches('生图提示词', '写作')).toBe(false);
  expect(nameMatches('生图提示词', '')).toBe(true);
});
