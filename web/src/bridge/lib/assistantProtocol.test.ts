// 和助手说话（助手第 05 张）：后台回的读得懂、网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边 AssistantSamplesTests 照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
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
