import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { COVERS_PATHS, parseCovers } from './coversProtocol';
import { createShell } from './shell';

describe('给 GitHub 项目换封面（GitHub这条线第 09 张）', () => {
  test('能换的几张：读得懂后台写的，没写的是 null；有一张读不懂整份不认（防：少一张、认错哪张在用）', () => {
    const covers = parseCovers(samples.savedProject.project.covers);
    expect(covers?.map((one) => [one.name, one.kind, one.current])).toEqual([
      ['original', 'original', false], ['HiGitHub', 'moved', false], ['own-1795058400', 'own', true],
    ]);
    expect(covers?.map((one) => one.at)).toEqual([null, null, new Date('2026-11-19T03:20:00Z')]);
    const chart = { name: 'original', kind: 'original', current: true };
    expect(parseCovers([chart])).toEqual([{ ...chart, at: null, src: null }]);
    expect(parseCovers([])).toEqual([]);
    for (const bad of [{ ...chart, name: '' }, { ...chart, kind: 'other' }, { ...chart, current: 1 }, { ...chart, at: '昨天' }, { ...chart, src: 3 }]) {
      expect(parseCovers([chart, bad])).toBeNull();
    }
    expect(parseCovers(undefined)).toBeNull();
  });

  test('发给外框的几条和样例一样', () => {
    const sent: Record<string, unknown>[] = [];
    const shell = createShell({ post: (message) => void sent.push(message as unknown as Record<string, unknown>), listen: () => () => {} });
    void shell.covers.pick();
    void shell.covers.add(7, '/Users/someone/Pictures/lamp.png');
    void shell.covers.use(7, 'original');
    const mine = sent.filter((one) => one.type === 'pick' || COVERS_PATHS.includes(String(one.path)));
    (['pickCover', 'addCover', 'useCover'] as const)
      .forEach((name, index) => expect({ ...mine[index], id: samples.webToShell[name].id }).toEqual(samples.webToShell[name]));
  });
});
