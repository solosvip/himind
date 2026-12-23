import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseItems } from './protocol';
import { parseReasons } from './reasonProtocol';
import { createShell } from './shell';

test('读得懂原因表：每个几条、AI 填不填、还要同意发给谁；写坏了不认', () => {
  const table = parseReasons(samples.reasonTable);
  expect(table).toEqual({ reasons: [{ id: 1, name: '写作参考', items: 12 }, { id: 3, name: '好工具', items: 0 }], filling: false, toAgree: 'm1' });
  expect(parseReasons({ reasons: [], filling: true })).toEqual({ reasons: [], filling: true, toAgree: null });
  // 防：有一个读不懂就悄悄少一个，用户以为原因丢了
  expect(parseReasons({ reasons: [{ id: 1, name: '写作参考' }], filling: true })).toBeNull();
  expect(parseReasons({ reasons: [] })).toBeNull();
});

test('每一条记着哪几个原因：没写就没有，写坏了整段不认', () => {
  expect(parseItems({ items: [samples.maybeItem] })?.[0]?.reasons).toEqual([1, 3]);
  expect(parseItems({ items: [{ ...samples.maybeItem, reasons: undefined }] })?.[0]?.reasons).toBeUndefined();
  expect(parseItems({ items: [{ ...samples.maybeItem, reasons: ['1'] }] })).toBeNull();
});

test('发出去的七条和样例一样', () => {
  const sent: object[] = [];
  const { reasons } = createShell({ post: (message) => sent.push(message), listen: () => {} }).filing;
  void reasons.read();
  void reasons.create('送人用');
  void reasons.rename(3, '趁手的工具');
  void reasons.order([2, 1, 3, 4, 5, 6, 7]);
  void reasons.mark(7, 3, true);
  void reasons.fill(true, true);
  void reasons.remove(3);
  const web = samples.webToShell;
  const want = [web.requestReasons, web.createReason, web.renameReason, web.orderReasons, web.markReason, web.fillReasons, web.removeReason];
  expect(sent.slice(-want.length).map((one, n) => ({ ...one, id: want[n]!.id }))).toEqual(want);
});
