// 看大图里存原尺寸图片（第 1 段第 20 张工单）：网页发的和样例一样，读得懂外框照样例回的
// （app/Tests/Samples/WindowMessages.json，Swift 那边 WindowMessageSamplesTests、SaveImageBridgeTests 也照它核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { MAX_SAVE_NAME, parseSaved } from './saveProtocol';
import { createShell, type Transport } from './shell';

test('外框回的存成的路径：读得懂，写错了算读不懂', () => {
  expect(parseSaved(samples.saved)).toEqual({ path: '/Users/me/Downloads/@amu_tools 2026-10-22 1.png' });
  // 防：外框写错了，提示条写「已存进 undefined」，在访达中显示拿着个相对路径
  for (const bad of [null, {}, { path: 7 }, { path: 'Downloads/a.png' }, '/a.png']) expect(parseSaved(bad)).toBeNull();
});

test('存图片、在访达中显示：网页发的和样例一样；名字太长截掉、空的叫「图片」（防：字段名和外框对不上，点了没反应）', () => {
  const sent: unknown[] = [];
  const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
  const shell = createShell(transport);
  void shell.saveImage(samples.webToShell.save.src, 'png', '@amu_tools 2026-10-22 1');
  void shell.revealSaved(samples.saved.path);
  void shell.saveImage(samples.webToShell.save.src, 'webp', '字'.repeat(MAX_SAVE_NAME + 5));
  void shell.saveImage(samples.webToShell.save.src, 'webp', '');
  // 第一条是外框一接上就说的 ready；编号是这一个外框里第几回问的，样例里按全部样例排的号写
  const [, save, reveal, long, empty] = sent as { id: number; name?: string }[];
  expect([{ ...save, id: 32 }, { ...reveal, id: 33 }]).toEqual([samples.webToShell.save, samples.webToShell.revealSaved]);
  expect(long?.name).toBe('字'.repeat(MAX_SAVE_NAME));
  expect(empty?.name).toBe('图片');
});
