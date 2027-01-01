// 和助手说话（助手第 05 张）：后台回的读得懂、网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边 AssistantSamplesTests 照同一份核对）。
import { describe, expect, test } from 'vitest';
import pages from '../../../../app/Tests/Samples/AssistantPages.json';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseGoing } from './assistantDeeds';
import { ASSISTANT_PATHS, parseLine, parsePast, parseTalk } from './assistantProtocol';
import { createShell } from './shell';

const [done, failed, asked] = samples.assistantTalk.lines;

describe('和助手说话', () => {
  test('说过的读得懂：答完的带着指到的几样，没答成的带着原因，正在答的带着在做哪一步、说的时候选中的字', () => {
    const [first, second, third] = parseTalk(samples.assistantTalk)!;
    expect(first).toMatchObject({ id: 10, state: 'done', problem: null, quote: null, doing: null, askedAt: new Date(done!.asked_at) });
    expect(first!.refs).toEqual([
      { key: 'x/101', kind: 'item', title: '纸船遇见纸鲸', id: 7, author: '编的画师', source: 'x' },
      { key: 'n0000000301', kind: 'topic', title: '纸船怎么折', id: null, author: null, source: null },
      { key: 'w1', kind: 'web', title: '纸船下水试验', id: null, author: 'paperboat.example', source: null, url: 'https://paperboat.example/water?id=1' },
    ]);
    expect(second).toMatchObject({ state: 'failed', problem: '余额不足', refs: [] });
    expect(third).toMatchObject({ state: 'running', quote: '漂出港口', doing: { kind: 'read', what: '纸船遇见纸鲸' } });
    expect(parsePast(samples.assistantPast)).toEqual([{ id: 3, said: '纸船怎么折才不沉', at: new Date('2026-11-09T06:00:00Z') }]);
  });

  test('有一句读不懂就整段不认，在做哪一步不认识的只当在答（防：画出半段聊天，或者多了一种步骤整段打不开）', () => {
    expect(parseTalk({ lines: [done, { ...failed, state: 'lost' }] })).toBeNull();
    expect(parseTalk({ lines: [{ ...done, refs: [{ key: 'x/1' }] }] })).toBeNull();
    expect(parsePast({ talks: [{ id: 3, said: '纸船' }] })).toBeNull();
    expect(parseLine({ ...asked, doing: { kind: 'dance' } })).toMatchObject({ state: 'running', doing: null });
    expect(parseLine({ ...asked, doing: { kind: 'web', what: '纸船' } })).toMatchObject({ doing: { kind: 'web', what: '纸船' } });
  });

  test('改报告的一段：在改哪一份、改好了撤不撤得了都读得懂；撤掉、带上选中的字在哪一段，发的和样例一样', () => {
    expect(parseLine(samples.assistantRevising)).toMatchObject({ doing: { kind: 'revise', what: '纸船怎么折', report: 4 }, undo: null });
    expect(parseLine(samples.assistantRevised)).toMatchObject({ state: 'done', undo: 'can' });
    expect(parseLine({ ...samples.assistantRevised, undo: 'maybe' })).toMatchObject({ undo: null });
    const sent: object[] = [], { assistant } = createShell({ post: (message) => sent.push(message), listen: () => {} });
    void assistant.undo(14);
    void assistant.say('这里再细一点', { page: '纸船怎么折', report: 4, quote: '差在底', passage: '两种折法1，差在底。' });
    const web = samples.webToShell, mine = sent.slice(-2);
    (['undoAssistantLine', 'sayAboutReport'] as const).forEach((name, at) => expect({ ...mine[at], id: web[name].id }, name).toEqual(web[name]));
    expect(ASSISTANT_PATHS).toContain(web.undoAssistantLine.path);
  });

  test('替他点的几样：做到哪一步、为什么要他点、带他去哪都读得懂；去哪读不懂的那一行照写，只是去不了；点「执行」发的和样例一样', () => {
    const { deeds } = parseLine(samples.assistantDeeds)!;
    expect(deeds!.map((one) => [one.id, one.state, one.undoable])).toEqual([
      [41, 'doing', false], [42, 'waiting', false], [43, 'done', true], [44, 'failed', false], [45, 'done', false], [46, 'done', false], [47, 'done', false],
    ]);
    expect(deeds![1]).toMatchObject({ title: '清空废纸篓：X', detail: '彻底删除后找不回来' });
    expect(deeds![3]!.problem).toBe('无法连接 Telegram');
    expect(deeds!.slice(4).map((one) => one.going)).toEqual([
      { how: 'here', page: { source: 'xhs', path: [] }, filter: 'starred' }, { how: 'here', page: { source: '提示词', path: [] }, kind: 'video' },
      { how: 'finder', ref: expect.objectContaining({ key: 'x/101', id: 7 }) },
    ]);
    const lost = parseLine({ ...samples.assistantDeeds, deeds: [{ id: 48, title: '月球', state: 'done', going: { how: 'fly', page: ['月球'] } }] });
    expect(lost!.deeds).toEqual([{ id: 48, title: '月球', detail: null, state: 'done', problem: null, undoable: false }]);
    expect(pages.filter(({ going }) => !parseGoing(going)?.page).map((one) => one.say), '后台说得出的每一页').toEqual([]);
    const sent: object[] = [], web = samples.webToShell.pickAssistantDeed;
    const { assistant } = createShell({ post: (message) => sent.push(message), listen: () => {} });
    void assistant.pick(42, 'run');
    expect({ ...sent.at(-1), id: web.id }).toEqual(web);
    expect(ASSISTANT_PATHS).toContain(web.path);
  });

  test('「存到知识库」摆出来的一屏、交出来的、没想成的都读得懂，没想成的带着是哪几条；点那一下、交出来，发的和样例一样', () => {
    const asking = parseLine(samples.assistantAsking)!;
    expect(asking.form!.blocks.map((one) => one.kind)).toEqual(['labels', 'choices', 'items', 'gaps', 'pages']);
    expect([asking.chosen, asking.keep]).toEqual([undefined, undefined]);
    expect(parseLine(samples.assistantHanded)).toMatchObject({ undo: 'can', chosen: samples.assistantHanded.chosen });
    expect(parseLine(samples.assistantUnkept)!.keep).toEqual({ items: [7, 9], topic: 'n0000000301' });
    expect(parseLine({ ...samples.assistantUnkept, keep: { items: [7] } })!.keep).toEqual({ items: [7] });
    const lost = [{ items: [] }, { items: ['7'] }, null].map((keep) => parseLine({ ...samples.assistantUnkept, keep })!);
    expect(lost.map((one) => [one.problem, one.keep]), '读不懂的当没有，那一句照看').toEqual(lost.map(() => ['余额不足', undefined]));
    const sent: object[] = [], web = samples.webToShell, { assistant } = createShell({ post: (message) => sent.push(message), listen: () => {} });
    void assistant.keep([7, 9], 'n0000000301');
    void assistant.fill(6, { use: ['u1'] }, ['use/u1'], '只要做法');
    (['keepItems', 'fillForm'] as const).forEach((name, at) => expect({ ...sent.slice(-2)[at], id: web[name].id }, name).toEqual(web[name]));
    expect(ASSISTANT_PATHS).toEqual(expect.arrayContaining([web.keepItems.path, web.fillForm.path]));
  });

  test('网页发的和样例一样：要这段、要正在答的那句、说一句、停下、新对话、要收起来的、接着收起来的那段说', () => {
    const sent: object[] = [];
    const { assistant } = createShell({ post: (message) => sent.push(message), listen: () => {} });
    void assistant.lines();
    void assistant.line(12);
    void assistant.say('这条讲了什么', { page: 'X', item: 7, quote: '纸船漂出港口' });
    void assistant.stop();
    void assistant.fresh();
    void assistant.past();
    void assistant.reopen(3);
    const web = samples.webToShell, mine = sent.slice(-7);
    (['requestAssistant', 'requestAssistantLine', 'sayToAssistant', 'stopAssistant', 'newAssistantTalk', 'requestPastTalks', 'reopenAssistantTalk'] as const)
      .forEach((name, at) => expect({ ...mine[at], id: web[name].id }, name).toEqual(web[name]));
    expect(ASSISTANT_PATHS).toEqual(expect.arrayContaining([web.sayToAssistant.path, web.reopenAssistantTalk.path]));
  });
});
