// 每日检查（助手第 09 张）：后台回的读得懂、网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseSheet } from './checkProtocol';
import { parseDone } from './editProtocol';

test('现在什么样：选没选模型、哪一批、几处等着点、上回哪天看的；没选过、没看过的没有编号和日子', () => {
  expect(parseSheet(samples.assistantCheck)).toEqual({ on: true, running: false, batch: 12, left: 2, checkedAt: new Date('2026-11-10T13:00:00Z'), off: false });
  expect(parseSheet(samples.assistantCheckOff)).toEqual({ on: false, running: false, batch: null, left: 0, checkedAt: null, off: false });
  expect(parseSheet({ ...samples.assistantCheck, off: true })?.off, '用户关掉了自动检查').toBe(true);
  expect(parseSheet({ on: true, running: false }), '缺一样就不认，不猜').toBeNull();
});

test('单子上的一处处：还没点的、点了不改的分得开，看了什么也在（防：认不出这两样，整张单子打不开）', () => {
  const { batch } = parseDone(samples.assistantCheckDone)!;
  expect([batch.kind, batch.looked]).toEqual(['check', { items: 14, prompts: 3, claims: 9, more: false }]);
  expect(batch.rows.map((one) => one.state)).toEqual(['asked', 'declined', 'asked']);
  expect(batch.rows[2]).toMatchObject({ kind: 'renamed', was: '蓝色的船', text: '纸船出港', prompt: { id: 3 } });
  expect(parseDone(samples.assistantEditDone)!.batch.looked, '别的几批没有').toBeNull();
});
