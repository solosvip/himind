import { expect, test } from 'vitest';
import { parseMarkdown } from '../../markdown';
import { ownTitle, sameHead } from './readme';

test('说明书开头的大标题就是项目名的不再写一遍，不一样的照写', () => {
  expect(ownTitle('Tiny Lamp', 'tiny-lamp')).toBeNull();
  expect(ownTitle('小台灯', 'tiny-lamp')).toBe('小台灯');
  expect(ownTitle(null, 'tiny-lamp')).toBeNull();
});

test('译文里点「#install」照原文里第几个标题跳（防：小标题翻成中文以后，页内的链接全点不动）', () => {
  const original = parseMarkdown('# Tiny Lamp\n\n## Install\n\na\n\n## Usage\n\n### Install\n\nb');
  const shown = parseMarkdown('# 小台灯\n\n## 安装\n\na\n\n## 用法\n\n### 安装\n\nb');
  expect(sameHead(original, shown, 'usage')).toBe('用法');
  expect(sameHead(original, shown, 'install-1')).toBe('用法/安装');
  expect(sameHead(original, shown, 'nowhere')).toBeNull();
  expect(sameHead(original, parseMarkdown('## 安装'), 'usage')).toBeNull();
});
