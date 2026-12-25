import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { INTROS_PATHS, parseIntros } from './introsProtocol';
import { createShell } from './shell';

describe('AI 写 GitHub 项目的中文介绍（GitHub这条线第 08 张）', () => {
  test('写到哪了：读得懂后台写的；没写的是 null；少一个数的整个不认', () => {
    const { until, ...rest } = samples.projectIntros;
    expect(parseIntros(samples.projectIntros)).toEqual({ ...rest, stopped: null, until: new Date(until) });
    const counts = { missing: 0, waiting: 0, filling: 0, failed: 0 };
    expect(parseIntros(counts)).toEqual({ ...counts, stopped: null, held: null, until: null });
    for (const bad of [null, {}, { ...counts, waiting: -1 }, { ...counts, failed: undefined }]) expect(parseIntros(bad)).toBeNull();
  });

  test('发给外框的几条和样例一样', () => {
    const sent: Record<string, unknown>[] = [];
    const shell = createShell({ post: (message) => void sent.push(message as unknown as Record<string, unknown>), listen: () => () => {} });
    void shell.intros.read();
    void shell.intros.act('fill');
    void shell.intros.write(7);
    void shell.intros.edit(7, {
      line: '床头灯', about: '一句命令开灯。', abilities: ['开灯'], scenes: [],
      tags: [], tech: ['Swift'], release: ['about'],
    });
    void shell.intros.decide(7, 'accept');
    const mine = sent.filter((one) => INTROS_PATHS.includes(String(one.path)));
    (['requestIntros', 'fillIntros', 'writeIntro', 'editIntro', 'decideDraft'] as const)
      .forEach((name, index) => expect({ ...mine[index], id: samples.webToShell[name].id }).toEqual(samples.webToShell[name]));
  });

  test('后台说没选模型（428）是 unset，提示条才有「选择模型」；别的没成照原话（防：v0.4.772 做的时候写成 409，点了只念一遍原话）', async () => {
    const sent: { id: number }[] = [];
    let receive: (raw: unknown) => void = () => {};
    const shell = createShell({ post: (message) => void sent.push(message as unknown as { id: number }), listen: (handler) => void (receive = handler) });
    const writing = shell.intros.write(7);
    receive({ type: 'response', id: sent.at(-1)!.id, status: 428, body: { error: '未选择模型' } });
    expect(await writing).toEqual({ ok: false, reason: 'unset', message: '未选择模型' });
    const missing = shell.intros.write(8);
    receive({ type: 'response', id: sent.at(-1)!.id, status: 422, body: { error: '不是 GitHub 项目' } });
    expect(await missing).toMatchObject({ ok: false, reason: 'failed', message: '不是 GitHub 项目' });
  });
});
