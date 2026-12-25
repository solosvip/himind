// 「收集」页「从哪里存进来」里 GitHub 星标那一行（GitHub这条线第 07 张）
import { describe, expect, test } from 'vitest';
import type { GitHubStars } from '../../bridge';
import { starsEntrance } from './entranceText';

const now = new Date(2026, 10, 19, 10, 0);
const until = new Date(2026, 10, 19, 11, 20);
const stars = (part: Partial<GitHubStars>): GitHubStars => ({
  stage: 'following', on: true, user: 'made-up-reader', hasKey: false, counted: null, total: 128, kept: 5, left: 0, skipped: 0, got: 0, looking: false,
  lookedAt: new Date(2026, 10, 19, 9, 57), trouble: null, until: null, paused: null, pausedUntil: null, ...part,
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
