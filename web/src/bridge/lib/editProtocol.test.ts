// 助手改过的（助手第 07 张）：后台回的读得懂、网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边 EditSamplesTests 照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseLine } from './assistantProtocol';
import { EDIT_PATHS, parseBatch, parseDone, parseEdits } from './editProtocol';
import { createShell } from './shell';

describe('助手改过的', () => {
  test('改过的几批：当时说的那句、改了几处、撤了几处、拿不准的几处；一共几批', () => {
    const { batches, total } = parseEdits(samples.assistantEdits)!;
    expect(total).toBe(60);
    expect(batches).toEqual([
      { id: 9, kind: 'change', title: '标星', said: '讲折纸的都标星', state: 'done', beganAt: new Date('2026-11-10T01:09:00Z'), done: 2, undone: 0, unsure: 0 },
      {
        id: 8, kind: 'sort', title: '整理尚未归类的', said: null, state: 'stopped', beganAt: new Date('2026-11-10T01:08:00Z'),
        done: 20, undone: 1, unsure: 4,
      },
    ]);
  });

  test('一批的每一处：放进哪、从哪拿出来、像哪几类、改成什么；没有了的分类没有编号', () => {
    const { batch, kept } = parseDone(samples.assistantEditDone)!, [filed, made, moved, unsure, star, reason, renamed] = batch.rows;
    expect([batch.total, batch.seen, batch.unsorted, batch.problem, batch.counts.get(3), kept]).toEqual([30, 24, 26, '余额不足', 12, [83]]);
    expect(filed).toMatchObject({ state: 'undone', item: 7, to: [{ id: 3, name: '折纸', up: '手工' }], mine: false, why: '讲的是怎么折' });
    expect(made).toMatchObject({ kind: 'made', item: null, place: { id: 9, name: '造船', up: null } });
    expect(moved).toMatchObject({ from: [{ id: null, name: '旧名字', up: null }], mine: true, why: null, note: '讲的是船' });
    expect(made!.note).toBeNull();
    expect(unsure).toMatchObject({ state: 'unsure', options: [{ id: 3 }] });
    expect([star!.on, reason!.on, reason!.text, renamed!.text]).toEqual([true, false, '想试试', '折纸']);
  });

  test('聊天里那一句：在归类的写着看到第几条、是哪一批，改完的带着改了几处；没改过东西的没有', () => {
    expect(parseLine(samples.assistantSorting)).toMatchObject({
      doing: { kind: 'sort', report: null, sort: { edit: 8, seen: 24, total: 30 } }, edit: { id: 8, state: 'running', done: 20 },
    });
    expect(parseLine(samples.assistantChanged)).toMatchObject({ undo: 'can', edit: { id: 9, kind: 'change', done: 2 } });
    expect(parseLine(samples.assistantReporting)!.edit).toBeUndefined();
  });

  test('带着标注的一句：读得懂指着哪几处、各写了什么；发出去的和样例一样，没带的不写', () => {
    const { said, notes } = parseLine(samples.assistantNoted)!;
    expect([said, notes]).toEqual(['', [{ row: 83, title: '纸船遇见纸鲸', text: '放进折纸' }, { row: 82, title: '造船', text: '叫船坞' }]]);
    expect(parseLine(samples.assistantChanged)!.notes).toBeUndefined();
    const sent: object[] = [], { assistant } = createShell({ post: (message) => sent.push(message), listen: () => {} });
    void assistant.say(said, { edit: 8 }, notes);
    void assistant.say('第二条撤回来', { page: '整理尚未归类的', edit: 8 }, []);
    const { sayWithNotes, sayAboutEdit } = samples.webToShell, mine = sent.slice(-2);
    expect([{ ...mine[0], id: sayWithNotes.id }, { ...mine[1], id: sayAboutEdit.id }]).toEqual([sayWithNotes, sayAboutEdit]);
  });

  test('改了知识库、提示词的：哪一页哪一句、原来和现在、凭哪句原话；没有了的只剩名字和那句话', () => {
    expect(parseLine(samples.assistantKnown)!.edit!.at).toEqual({ topic: 'n0000000011', claim: 's0000000012' });
    expect(parseEdits(samples.assistantEdits)!.batches[0]!.at).toBeUndefined();
    const [worded, part, marked, moved, trashed] = parseBatch(samples.assistantEditKnown)!.rows;
    expect(worded).toMatchObject({ kind: 'worded', was: '第一遍水等两分钟', text: '第二遍水等两分钟', mine: true, prompt: null, place: null });
    expect(worded!.known).toEqual({ topic: 'n0000000011', name: '折纸船', claim: 's0000000012', said: null, section: null, passage: null });
    expect(worded!.quote).toMatchObject({ text: '第二遍等两分钟再下水', item: { id: 7, kind: 'item', title: '纸船怎么防水' } });
    expect(part).toMatchObject({ state: 'undone', text: null, quote: { item: null, text: '原文没有了' } });
    expect(part!.known).toMatchObject({ topic: null, section: '结论', passage: 'p0000000003' });
    expect([marked!.known!.said, marked!.was, marked!.text, moved!.prompt, trashed!.prompt!.id, trashed!.on]).toEqual(
      ['蜡纸不能折', 'single', 'wrong', { id: 3, title: '漂着的纸船' }, null, true],
    );
    const sent: object[] = [], { assistant } = createShell({ post: (message) => sent.push(message), listen: () => {} }), { sayAtClaim } = samples.webToShell;
    void assistant.say('这里写的不对', { page: '主题', topic: 'n0000000011', claim: 's0000000012' });
    expect({ ...sent.at(-1), id: sayAtClaim.id }).toEqual(sayAtClaim);
  });

  test('有一处读不懂就整批不认（防：少列了一处，用户以为没动过）', () => {
    const { batch } = samples.assistantEditDone, [row] = batch.rows;
    expect(parseBatch({ ...batch, rows: [row, { ...row, kind: 'song' }] })).toBeNull();
    expect(parseBatch({ ...batch, rows: [{ ...row, to: [{ id: 3 }] }] })).toBeNull();
    expect(parseBatch({ ...batch, rows: [{ ...row, known: { topic: 'n1' } }] })).toBeNull();
    expect(parseEdits({ batches: [{ id: 1, title: '缺日子', kind: 'sort', state: 'done' }], total: 1 })).toBeNull();
  });

  test('网页发的和样例一样：要名单、要全部的、要一批、撤整批、撤一处、再改一次、点放哪、又不放了', () => {
    const sent: object[] = [];
    const { edits } = createShell({ post: (message) => sent.push(message), listen: () => {} });
    void edits.list();
    void edits.list(true);
    void edits.one(8);
    void edits.undo(8);
    void edits.undo(8, [81]);
    void edits.redo(8, [81]);
    void edits.pick(84, 3);
    void edits.pick(84, null);
    const web = samples.webToShell, mine = sent.slice(-8);
    (['requestEdits', 'requestAllEdits', 'requestEdit', 'undoEdits', 'undoEdit', 'redoEdit', 'pickEdit', 'unpickEdit'] as const)
      .forEach((name, at) => expect({ ...mine[at], id: web[name].id }, name).toEqual(web[name]));
    expect(EDIT_PATHS).toHaveLength(5);
  });
});
