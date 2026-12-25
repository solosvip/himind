import { expect, test } from 'vitest';
import type { GitHubStars } from '../../bridge';
import { litOf, startOf } from './start';

const stars = (part: Partial<GitHubStars>): GitHubStars => ({
  stage: 'following', on: true, user: 'made-up-reader', hasKey: false, counted: null, total: 128, kept: 5, left: 0, skipped: 0, got: 0, looking: false,
  lookedAt: null, trouble: null, until: null, paused: null, pausedUntil: null, ...part,
});
const step = (part: Partial<GitHubStars>, { none = false, begun = false } = {}) => startOf(stars(part), { none, begun })?.step ?? null;

test('一个项目都没有才请人填用户名；填过的照走到哪一步出（防：有了项目还占着一大块）', () => {
  expect(startOf(null, { none: true, begun: false })).toBeNull();
  expect(step({ stage: 'off', user: null }, { none: true })).toBe('ask');
  expect(step({ stage: 'off', user: null })).toBeNull();
  expect(step({ stage: 'counting' })).toBe('counting');
  expect(step({ stage: 'choosing' })).toBe('choosing');
});

test('收着的时候写收了几个；暂停、收完了各是一步；关掉再打开照记下的接着（防：重开一次就不知道收到哪了）', () => {
  expect(startOf(stars({ got: 12, left: 111 }), { none: false, begun: true })).toEqual({ step: 'running', total: 123, got: 12 });
  expect(step({ got: 12, left: 111, on: false }, { begun: true })).toBe('paused');
  expect(step({ got: 123, left: 0 }, { begun: true })).toBe('done');
  expect(step({ got: 120, left: 3 }, { begun: true })).toBe('running');
});

test('平时新点的几个、早就收完的不出来；没在这里开始、还剩很多的也出（防：点一个新星标就冒出一大块）', () => {
  expect(step({ got: 380, left: 0 })).toBeNull();
  expect(step({ got: 380, left: 2 })).toBeNull();
  expect(step({ got: 5, left: 300 })).toBe('running');
});

test('要用户去改的说出来；himind 自己会再来的不算；早收完了的不在这里说（设置里有）', () => {
  expect(step({ stage: 'counting', trouble: 'hidden' })).toBe('stuck');
  expect(step({ trouble: 'bad_key' }, { none: true })).toBe('stuck');
  expect(step({ stage: 'counting', trouble: 'too_fast' })).toBe('counting');
  expect(step({ got: 380, trouble: 'bad_key' })).toBeNull();
});

test('那片星照收了几成亮：没开始不亮，统计时最多一半，收完全亮', () => {
  const lit = (part: Partial<GitHubStars>, counted: number | null = null) => litOf(startOf(stars(part), { none: true, begun: true })!, counted);
  expect(lit({ stage: 'off', user: null })).toBe(0);
  expect([lit({ stage: 'counting' }, 200), lit({ stage: 'counting' }, 9000), lit({ stage: 'choosing' })]).toEqual([0.2, 0.5, 0.5]);
  expect([lit({ got: 30, left: 90 }), lit({ got: 120 })]).toEqual([0.25, 1]);
});
