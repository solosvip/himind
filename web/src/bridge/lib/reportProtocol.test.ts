// 助手写的报告（助手第 06 张）：后台回的读得懂、网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边 AssistantSamplesTests 照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseLine } from './assistantProtocol';
import { parseReport, parseReports, REPORT_PATHS } from './reportProtocol';
import { createShell } from './shell';

describe('助手写的报告', () => {
  test('名单：开头那段答、用了几条；还没写出来的没有那一段；废纸篓里的另外列着', () => {
    const { reports, trashed } = parseReports(samples.assistantReports)!;
    expect(trashed.map(({ id, title, state }) => [id, title, state])).toEqual([[3, '纸船怎么折不沉', 'stopped']]);
    expect(reports).toEqual([
      { id: 5, title: '纸鲸有几种', state: 'writing', beganAt: new Date('2026-11-10T01:05:00Z'), lead: null, used: 0 },
      { id: 4, title: '纸船怎么折', state: 'done', beganAt: new Date('2026-11-10T01:03:00Z'), lead: '两种折法，差在底。', used: 3 },
    ]);
  });

  test('一份：小标题、段落、带图的一步步、表格、并排的图都读得懂；删了的那条写着没有了', () => {
    const report = parseReport(samples.assistantReport)!;
    expect(report.blocks.map((one) => one.kind)).toEqual(['text', 'heading', 'list', 'table', 'figures']);
    expect([report.edits, ...report.blocks.map((one) => one.changing)]).toEqual([1, true, undefined, undefined, undefined, undefined]);
    expect(report.blocks[2]).toMatchObject({
      ordered: true,
      items: [
        { text: '对折两回[[n0000000301]]', figures: [{ key: 'x/101', film: false, width: 1200, height: 800, poster: null }] },
        { text: '把底撑开', figures: [], changing: true },
      ],
    });
    expect(report.blocks[4]).toMatchObject({ figures: [{ key: 'p5', film: true, width: null }] });
    expect(report.sources.map((one) => [one.group, one.kind, one.gone, one.note, one.id])).toEqual([
      ['knowledge', 'topic', false, '手工 › 折纸', null], ['item', 'item', true, null, null], ['prompt', 'prompt', false, '视频提示词 · 编的模型', 5],
      ['web', 'web', false, 'paperboat.example', null],
    ]);
    expect(report.sources.map((one) => one.url)).toEqual([undefined, undefined, undefined, 'https://paperboat.example/water?id=1']);
    expect(parseReport(samples.assistantReportWriting)).toMatchObject({ state: 'writing', checking: true, blocks: [], sources: [] });
    expect(parseLine(samples.assistantReporting)).toMatchObject({ doing: { kind: 'write', what: '纸船怎么折', report: 4 }, refs: [{ kind: 'report', id: 4 }] });
  });

  test('有一块读不懂就整份不认（防：少了一段，看着还像一份全的）', () => {
    expect(parseReport({ ...samples.assistantReport, blocks: [{ kind: 'song', text: '唱' }] })).toBeNull();
    expect(parseReport({ ...samples.assistantReport, sources: [{ key: 'x/1' }] })).toBeNull();
    expect(parseReports({ reports: [{ id: 1, title: '缺日子', state: 'done' }], trashed: [] })).toBeNull();
  });

  test('网页发的和样例一样：要名单、要一份、改名、移到废纸篓、放回来、彻底删除、撤掉最近改的、在访达中显示', () => {
    const sent: object[] = [];
    const { reports } = createShell({ post: (message) => sent.push(message), listen: () => {} });
    void reports.list();
    void reports.one(4);
    void reports.rename(4, '纸船折法');
    void reports.remove(4);
    void reports.restore(4);
    void reports.purge([3]);
    void reports.undo(4);
    void reports.reveal(4);
    const web = samples.webToShell, mine = sent.slice(-8);
    (['requestReports', 'requestReport', 'renameReport', 'removeReport', 'restoreReport', 'purgeReports', 'undoReport', 'revealReport'] as const)
      .forEach((name, at) => expect({ ...mine[at], id: web[name].id }, name).toEqual(web[name]));
    expect(REPORT_PATHS).toHaveLength(7);
  });
});
