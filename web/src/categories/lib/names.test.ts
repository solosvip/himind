import { expect, test } from 'vitest';
import { freshName } from './names';

test('新建分类先起的名字不和已有的重（拖到「新建分类」上时）', () => {
  expect(freshName([])).toBe('新分类');
  // 防：第二次拖进来又叫「新分类」，后台说名字重了，拖进来的那几条没放进去
  expect(freshName(['新分类'])).toBe('新分类 2');
  expect(freshName(['新分类', '新分类 2', 'AI 工具'])).toBe('新分类 3');
});
