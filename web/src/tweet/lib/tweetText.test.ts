import { expect, test } from 'vitest';
import { textParts } from './tweetText';

test('话题、@ 谁、链接单独切出来写成蓝色，别的照写', () => {
  expect(textParts('试了 #Claude 和 @amu_tools 说的 https://x.com/a/1 很好用')).toEqual([
    { text: '试了 ', link: false },
    { text: '#Claude', link: true },
    { text: ' 和 ', link: false },
    { text: '@amu_tools', link: true },
    { text: ' 说的 ', link: false },
    { text: 'https://x.com/a/1', link: true },
    { text: ' 很好用', link: false },
  ]);
  // 话题到中文标点为止；光一个 # 不算
  expect(textParts('#提示词，拿去用 #')).toEqual([
    { text: '#提示词', link: true },
    { text: '，拿去用 #', link: false },
  ]);
  expect(textParts('')).toEqual([]);
});
