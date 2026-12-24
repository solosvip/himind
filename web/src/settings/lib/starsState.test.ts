// GitHub 星标那一行写什么（GitHub这条线第 07 张）
import { describe, expect, test } from 'vitest';
import type { GitHubStars } from '../../bridge';
import { starsEntrance } from './entranceText';
import { needsYou, restOf, starsLine } from './starsState';

const now = new Date(2026, 10, 19, 10, 0);
const until = new Date(2026, 10, 19, 11, 20);
const stars = (part: Partial<GitHubStars>): GitHubStars => ({
  stage: 'following', on: true, user: 'made-up-reader', hasKey: false, counted: null, total: 128, kept: 5, left: 0, skipped: 0, got: 0, looking: false,
  lookedAt: new Date(2026, 10, 19, 9, 57), trouble: null, until: null, paused: null, pausedUntil: null, ...part,
});
const text = (part: Partial<GitHubStars>) => starsLine(stars(part), now).text;

describe('GitHub 星标那一行', () => {
  test('走到哪一步写哪一步：没填、正在统计、等你选、正在保存、跟着、关着', () => {
    expect(text({ stage: 'off', on: false, user: null })).toBe('填写后先统计你点过多少个星标，再由你选择保存哪些');
    expect(text({ stage: 'counting', counted: 0, lookedAt: null })).toBe('正在统计星标');
    expect(text({ stage: 'counting', counted: 1200, lookedAt: null })).toBe('正在统计星标，已读取 1,200 个');
    expect(text({ stage: 'choosing' })).toBe('点过 128 个星标，himind 中已有 5 个');
    expect(text({ left: 118 })).toBe('正在保存，还剩 118 个');
    expect(text({ got: 12 })).toBe('3分钟前查看过 · 已保存 12 个');
    expect(text({})).toBe('3分钟前查看过 · 暂无新点的星标');
    expect(text({ lookedAt: null })).toBe('正在查看星标');
    expect(text({ on: false })).toBe('已关闭，期间新点的星标会在开启后一并保存');
  });

  test('要你去改的是红字、说去哪里改；himind 自己会再来的写几点，不红（防：等一会儿就好的也写成红字，像坏了）', () => {
    for (const trouble of ['no_user', 'hidden', 'bad_key'] as const) expect(starsLine(stars({ trouble, until }), now).tone).toBe('error');
    expect(text({ trouble: 'hidden', until })).toBe('无法读取 made-up-reader 的星标，主页可能设为私密。请在 GitHub 上取消私密，或在下方填写只读密钥');
    expect(starsLine(stars({ trouble: 'too_fast', until }), now)).toEqual({ text: 'GitHub 限制了访问频率，11:20 自动继续' });
    expect(starsLine(stars({ trouble: 'offline', until }), now)).toEqual({ text: '无法连接 GitHub，11:20 自动重试' });
    expect(text({ trouble: 'down' })).toBe('GitHub 暂时无法读取星标，稍后自动重试');
    expect(text({ left: 118, paused: 'GitHub 限制了访问频率', pausedUntil: until })).toBe('GitHub 限制了访问频率，11:20 自动继续，还剩 118 个');
  });

  test('还没有的有几个；要不要你去改', () => {
    expect(restOf(stars({}))).toBe(123);
    expect(restOf(stars({ total: 3, kept: 5 }))).toBe(0);
    expect([needsYou(stars({ trouble: 'hidden' })), needsYou(stars({ trouble: 'offline' })), needsYou(stars({}))]).toEqual([true, false, false]);
  });
});

describe('「收集」页的那一行', () => {
  test('没设灰点，等你选、要你去改黄点，别的绿勾', () => {
    expect(starsEntrance(undefined, now)).toEqual({ text: '正在读取', state: 'off' });
    expect(starsEntrance(stars({ stage: 'off', on: false, user: null }), now)).toEqual({ text: '未设置', state: 'off' });
    expect(starsEntrance(stars({ on: false }), now).state).toBe('off');
    expect(starsEntrance(stars({ stage: 'choosing' }), now)).toEqual({ text: '点过 128 个星标，himind 中已有 5 个，请选择是否保存其余的', state: 'attention' });
    expect(starsEntrance(stars({ trouble: 'bad_key' }), now).state).toBe('attention');
    expect(starsEntrance(stars({ trouble: 'too_fast', until }), now).state).toBe('on');
    expect(starsEntrance(stars({ got: 12 }), now)).toEqual({ text: '3分钟前查看过 · 已保存 12 个', state: 'on' });
  });
});
