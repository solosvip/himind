// 电脑上的文件那几条的格式（第 01 张）：网页读得懂外框、后台照样例发的，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseLocalKinds } from './localFilesProtocol';
import { parseIncoming, type Outgoing } from './protocol';

test('外框说拷到哪了、收完了', () => {
  expect(parseIncoming(samples.shellToWeb.adding)).toEqual(samples.shellToWeb.adding);
  expect(parseIncoming(samples.shellToWeb.added)).toEqual(samples.shellToWeb.added);
  expect(parseIncoming({ ...samples.shellToWeb.added, added: [{ id: 0, source: 'video', name: 'a' }] })).toBeNull();
});

test('能收哪几种、取消添加', () => {
  expect(parseLocalKinds(samples.localKinds)).toEqual(samples.localKinds.kinds);
  const cancel: Outgoing = { type: 'cancelAdding' };
  expect(samples.webToShell.cancelAdding).toEqual(cancel);
});
