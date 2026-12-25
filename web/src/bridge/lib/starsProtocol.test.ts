// 跟着 GitHub 星标那几条的格式（GitHub这条线第 07 张）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { createShell, type Transport } from './shell';
import { GITHUB_PROFILE_SETTINGS, NEW_STARS_KEY, parseStarLog, parseStars, STARS_PATHS } from './starsProtocol';

const BARE = { stage: 'off', on: false, has_key: false, left: 0, skipped: 0, got: 0, looking: false };

describe('GitHub 星标', () => {
  test('后台回的读得懂：字段名换成网页的写法、时间换成 Date', () => {
    const until = new Date('2026-11-19T03:20:00Z');
    expect(parseStars(samples.githubStars)).toEqual({
      stage: 'following', on: true, user: 'made-up-reader', hasKey: true, counted: null, total: 128, kept: 5, left: 118, skipped: 0, got: 12,
      looking: false, lookedAt: new Date('2026-11-19T02:00:00Z'), trouble: 'too_fast', until, paused: 'GitHub 限制了访问频率', pausedUntil: until,
    });
  });

  test('没写的是 null；读不懂的整个不认', () => {
    expect(parseStars(BARE)).toMatchObject({ stage: 'off', user: null, total: null, kept: null, lookedAt: null, trouble: null, paused: null });
    expect(parseStars({ ...BARE, stage: 'sleeping' })).toBeNull();
    expect(parseStars({ ...BARE, stage: 'following' })).toBeNull();
    expect(parseStars({ ...samples.githubStars, trouble: 'sad' })).toBeNull();
    expect(parseStars({ ...samples.githubStars, left: -1 })).toBeNull();
    expect(parseStars({ ...samples.githubStars, looked_at: '昨天' })).toBeNull();
    expect(parseStars({ ...samples.githubStars, total: '128' })).toBeNull();
  });

  test('同步记录：收下的、归档的、没收成的都读得懂，没写原因的是 null；读不懂的整个不认', () => {
    const looked = new Date('2026-11-19T02:00:00Z');
    expect(parseStarLog(samples.githubStarLog)).toEqual([
      { kind: 'failed', name: 'made-up/lamp-9', at: new Date('2026-11-19T03:20:00Z'), problem: '项目已删除或转为私有' },
      { kind: 'saved', name: 'made-up/lamp', at: looked, problem: null },
      { kind: 'archived', name: 'made-up/kettle', at: looked, problem: null },
    ]);
    const [entry] = samples.githubStarLog.entries;
    for (const wrong of [{ kind: 'lost' }, { at: '昨天' }, { name: 3 }, { problem: 3 }]) expect(parseStarLog({ entries: [{ ...entry, ...wrong }] })).toBeNull();
    expect(parseStarLog({})).toBeNull();
  });

  test('网页发的八条和样例一样（编号是发的第几条，不比）', () => {
    const sent: object[] = [];
    const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
    const { stars } = createShell(transport);
    void stars.read();
    void stars.turn(false);
    void stars.follow('made-up-reader');
    void stars.start(true);
    void stars.look();
    void stars.setKey('made_up_read_only_key_0001');
    void stars.remove();
    void stars.log();
    const web = samples.webToShell;
    const wanted = [web.requestStars, web.turnStars, web.followStars, web.startStars, web.lookStars, web.setStarsKey, web.removeStars, web.requestStarLog];
    expect(sent.slice(-8).map((one, at) => ({ ...one, id: wanted[at]!.id }))).toEqual(wanted);
    expect([NEW_STARS_KEY, GITHUB_PROFILE_SETTINGS]).toEqual([web.openStarsKey.url, web.openGitHubProfile.url]);
    expect(new Set(wanted.map((one) => one.path))).toEqual(new Set(STARS_PATHS));
  });
});
