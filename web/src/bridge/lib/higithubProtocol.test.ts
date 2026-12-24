import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { HIGITHUB_PATHS, parseHiGitHub, parseHiGitHubLook } from './higithubProtocol';
import { createShell } from './shell';

describe('从 HiGitHub 导入（GitHub这条线第 06 张）', () => {
  test('看一眼看到的：两边对着同一份样例；缺一样算读不懂（防：把没读到的当成 0 个）', () => {
    expect(parseHiGitHubLook(samples.higithubLook)).toEqual({
      path: '/Users/someone/Downloads/higithub-export-2026-11-19.json', exportedAt: new Date('2026-11-19T02:00:00Z'),
      active: { total: 357, had: 12, intros: 355, covers: 340 }, archived: { total: 8, had: 0, intros: 8, covers: 2 },
      matched: 11, fresh: ['台灯', '床头的'], unreadable: 1,
    });
    const { exported_at: _at, ...undated } = samples.higithubLook;
    expect(parseHiGitHubLook(undated)?.exportedAt).toBeNull();
    for (const bad of [{ active: { total: 3 } }, { archived: null }, { fresh: [3] }, { matched: -1 }, { path: '' }]) {
      expect(parseHiGitHubLook({ ...samples.higithubLook, ...bad })).toBeNull();
    }
  });

  test('导到哪了、说明书还剩几个：没有的那几样是 null', () => {
    const { until, ...sample } = samples.higithubImport;
    expect(parseHiGitHub(samples.higithubImport)).toEqual({ ...sample, message: null, until: new Date(until) });
    const { held: _held, ...going } = sample;
    expect(parseHiGitHub(going)).toMatchObject({ held: null, until: null });
    for (const bad of [{ phase: 'copying' }, { left: -1 }, { paused: 'no' }, { held: 3 }, { until: 'soon' }]) {
      expect(parseHiGitHub({ ...samples.higithubImport, ...bad })).toBeNull();
    }
  });

  test('发给外框的几条和样例一样', () => {
    const sent: Record<string, unknown>[] = [];
    const shell = createShell({ post: (message) => void sent.push(message as unknown as Record<string, unknown>), listen: () => () => {} });
    const path = '/Users/someone/Downloads/higithub-export-2026-11-19.json';
    void shell.higithub.pick();
    void shell.higithub.read();
    void shell.higithub.look(path);
    void shell.higithub.start(path, false);
    void shell.higithub.readmes('pause');
    const web = samples.webToShell;
    const mine = sent.filter((one) => one.type === 'pick' || HIGITHUB_PATHS.includes(String(one.path)));
    (['pickHiGitHub', 'requestHiGitHub', 'lookHiGitHub', 'startHiGitHub', 'pauseReadmes'] as const)
      .forEach((name, index) => expect({ ...mine[index], id: web[name].id }).toEqual(web[name]));
  });
});
