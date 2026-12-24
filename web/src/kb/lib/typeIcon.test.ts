import { expect, test } from 'vitest';
import { typeIcon } from './typeIcon';

test('认得的条目类型各有图标，认不得的用文档图标', () => {
  expect(typeIcon('深度参考')).toBe('doc');
  expect(typeIcon('新的类型')).toBe('doc');
  expect(typeIcon('产品档案')).toBe('cloud');
});
