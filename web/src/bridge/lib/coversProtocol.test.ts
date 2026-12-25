import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { COVERS_PATHS, parseCovers, parsePrompt, parseQuote, parseRedraw, parseRedraws } from './coversProtocol';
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
    void shell.covers.draw(7);
    void shell.covers.dismiss(7);
    void shell.covers.drawMany([7, 8], true);
    void shell.covers.cancel();
    void shell.covers.redraws();
    void shell.covers.prompt();
    void shell.covers.setPrompt('给 {项目名} 画一张封面：{项目介绍}');
    void shell.covers.setPrompt(null);
    const mine = sent.filter((one) => one.type === 'pick' || COVERS_PATHS.includes(String(one.path)));
    const names = [
      'pickCover', 'addCover', 'useCover', 'drawCover', 'dismissCover', 'drawCovers', 'cancelCovers', 'requestCoverRedraws',
      'requestCoverPrompt', 'editCoverPrompt',
    ] as const;
    names.forEach((name, index) => expect({ ...mine[index], id: samples.webToShell[name].id }).toEqual(samples.webToShell[name]));
    expect(mine.at(-1)).toMatchObject({ method: 'POST', path: '/v1/github/covers/prompt', body: '{}' });
  });

  test('重做到哪了、哪几个在画、提示词：读得懂后台写的；不认得的走到哪不认（防：没画成当成在画，一直转）', () => {
    expect(parseRedraw(samples.coverRedraw)).toEqual({ phase: 'drawing', since: new Date('2026-11-19T03:20:00Z'), problem: null, price: 0.24, kept: false });
    expect(parseRedraw(samples.savedProject.project.redraw)).toEqual({ phase: 'failed', since: null, problem: '账户余额不足（402）', price: 0.24, kept: false });
    expect(parseRedraw(samples.coverRedrawKept)).toEqual({ phase: 'failed', since: null, problem: '等待 20 分钟后仍未收到图片', price: 0.24, kept: true });
    expect(parseRedraw({ phase: 'unset' })).toEqual({ phase: 'unset', since: null, problem: null, price: null, kept: false });
    for (const bad of [undefined, null, {}, { phase: 'other' }]) expect(parseRedraw(bad)).toBeNull();
    expect(parseRedraws(samples.coverRedraws)).toEqual({
      drawing: [
        { id: 7, name: 'made-up-author/tiny-lamp', problem: null, waiting: false }, { id: 9, name: 'made-up-author/wall-clock', problem: null, waiting: true },
      ],
      failed: [{ id: 8, name: 'made-up-author/desk-fan', problem: '密钥不对', waiting: false }],
    });
    expect(parseQuote(samples.coverQuote)).toEqual({ count: 12, kept: 2, going: 1, price: 0.24, parallel: 4 });
    expect(parseQuote({ count: 1, kept: 0, going: 0, parallel: 4 })?.price).toBeNull();
    const none = { count: 1, kept: 0, going: 0, parallel: 4 };
    for (const bad of [undefined, {}, { ...none, count: -1 }, { ...none, parallel: 0 }]) expect(parseQuote(bad)).toBeNull();
    for (const bad of [undefined, { drawing: [] }, { drawing: [{ id: 'a', name: 'x' }], failed: [] }]) expect(parseRedraws(bad)).toBeNull();
    expect(parsePrompt(samples.coverPrompt)).toEqual({ text: '给 {项目名} 画一张封面：{项目介绍}', standard: false });
    expect(parsePrompt({ text: '', standard: true })).toBeNull();
  });

  test('没给「重做封面」选模型（428）读成 unset，才指得了路（防：当成普通没成，提示条上没有按钮）', async () => {
    let answer: (raw: unknown) => void = () => {};
    const body = { error: '未选择图片生成模型' };
    const shell = createShell({
      post: (message) => void (message.type === 'request' && setTimeout(() => answer({ type: 'response', id: message.id, status: 428, body }))),
      listen: (receive) => ((answer = receive), () => {}),
    });
    expect(await shell.covers.draw(7)).toEqual({ ok: false, reason: 'unset', message: body.error });
  });
});
