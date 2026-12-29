// 「收藏、知识库和提示词」那几条的格式（知识库第 07 张）：后台照样例写的网页读得懂，网页发的和样例一样
// （app/Tests/Samples/WindowMessages.json，Swift 那边 ShellTests/ReadingSamplesTests 照同一份核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseReading, parseReadingGuide } from './readingProtocol';
import { createShell, type Transport } from './shell';

test('读得懂后台写的：没出错的 error 是 null；缺了、写错了的当读不懂', () => {
  expect(parseReading(samples.reading)).toEqual({ on: true, saving: false, error: null });
  expect(parseReading(samples.readingTaken)).toEqual({ on: true, saving: false, error: '端口 17862 被别的程序占着' });
  expect(parseReadingGuide(samples.readingGuide)).toBe('请帮我接入 himind。');
  const broken = [null, {}, { on: 'yes', saving: false }, { on: true }, { on: true, saving: 1 }, { on: true, saving: false, error: 3 }];
  for (const bad of broken) expect(parseReading(bad)).toBeNull();
  // 防：复制了一段空的，还说已复制
  for (const bad of [null, {}, { text: '' }]) expect(parseReadingGuide(bad)).toBeNull();
});

test('网页发的和样例一样：看、打开、允许存、要说明、标不给其他 AI 看（正文照字段比；编号不比）', () => {
  const sent: { id: number; body?: string }[] = [];
  const transport: Transport = { post: (message) => sent.push(message as { id: number; body?: string }), listen: () => {} };
  const shell = createShell(transport);
  void shell.settings.reading();
  void shell.settings.changeReading({ on: true });
  void shell.settings.changeReading({ saving: true });
  void shell.settings.readingGuide();
  void shell.mark([7], { withheld: true });
  const plain = (message: { id: number; body?: string }) => ({
    ...message,
    id: 0,
    ...(message.body !== undefined && { body: JSON.parse(message.body) as unknown }),
  });
  const web = samples.webToShell;
  // 第一条是外框一接上就说的 ready
  expect(sent.slice(1).map(plain)).toEqual([web.requestReading, web.turnReadingOn, web.turnSavingOn, web.requestReadingGuide, web.withholdItems].map(plain));
});
