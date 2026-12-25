import { describe, expect, test } from 'vitest';
import { parseAddress } from './link';

const project = (text: string) => parseAddress(text)?.project?.url ?? null;

describe('输入框里贴的网址', () => {
  test('项目：带不带 https、后面跟着什么、夹在一句话里，都认出是哪个', () => {
    const lamp = 'https://github.com/made-up-author/tiny-lamp';
    for (const text of [
      lamp, 'github.com/made-up-author/tiny-lamp', 'http://www.github.com/made-up-author/tiny-lamp.git', `${lamp}?tab=readme-ov-file#usage`,
      `${lamp}/issues/3`, 'git@github.com:made-up-author/tiny-lamp.git', `看看这个${lamp}，挺好用`, `（${lamp}）`, `${lamp}.`,
    ]) expect(project(text), text).toBe(lamp);
  });

  test('不是项目的说得出是什么：别人的主页、GitHub 自己的页、别的网站', () => {
    expect(parseAddress('https://github.com/made-up-author')).toEqual({ project: null, account: 'made-up-author' });
    for (const text of ['https://github.com/topics/lamp', 'github.com/trending', 'https://example.com/a/b', 'https://github.com/bad_name/x']) {
      expect(parseAddress(text), text).toEqual({ project: null, account: null });
    }
  });

  test('不是网址的照常当词找（防：搜「node.js/express」被当成网址，一个都找不到）', () => {
    for (const text of ['', '视频 字幕', 'node.js/express', 'made-up-author/tiny-lamp', 'https://', 'https://gith', 'github.com']) {
      expect(parseAddress(text), text).toBeNull();
    }
  });
});
