// 「开始使用」每一件去的设置页真有、平常就露着（防：页名写错一个字、或者那一页是后几段才露的，点了悄悄跳到设置第一页）。
import { describe, expect, test } from 'vitest';
import { SETTINGS } from '../../nav';
import { ADVANCED, settingsTab } from '../../settings';
import { START_STEPS } from './startSteps';

describe('「开始使用」每一件去哪', () => {
  test.each([
    ['plugin', ['收集', '浏览器插件']],
    ['phone', ['收集', 'iPhone']],
    ['backup', ['备份']],
    ['ai', ['模型']],
    ['semantic', ['模型']],
  ] as const)('%s 去 %j', (key, path) => {
    expect(START_STEPS[key].to()).toEqual({ source: SETTINGS, path });
  });
  // 「高级」平常藏着，只在它露着时清单才列这一件（待定第 37 张）
  test('导入旧推文去「高级」', () => {
    expect(START_STEPS.old_tweets.to()).toEqual(settingsTab(ADVANCED));
  });
  test('收藏 GitHub 星标去 GitHub 的首页', () => {
    expect(START_STEPS.github.to()).toEqual({ source: 'github', path: [] });
  });
});
