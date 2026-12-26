// 设置「给其他 AI 用」里「本地模型」那几条的格式（本地模型共享第 03 张）：后台照样例写的网页读得懂，网页发的和样例一样
// （app/Tests/Samples/WindowMessages.json，Swift 那边 ShellTests/ModelSharingSamplesTests 照同一份核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { createShell, type Transport } from './shell';
import { parseProgramKey, parseSharing } from './sharingProtocol';

const ID = '5f0c2a7e-9b1d-4c3e-8a6f-2d4b7e1c9a30';
const KEY = 'hm-c2FtcGxlLWtleS1mb3ItdGhlLXdpbmRvdy1zYW1wbGVz';
const ADDRESS = 'http://127.0.0.1:17862/v1';

test('设置页那一块：程序用过没有、今天几回；没写 last_used 的是 null；每个模型带着它是干什么的', () => {
  expect(parseSharing(samples.sharing)).toEqual({
    on: true,
    address: ADDRESS,
    programs: [
      { id: ID, name: '记忆系统', added: '2026-12-04 21:05', lastUsed: '2026-12-04 21:50', today: { requests: 128, texts: 3412, seconds: 0 } },
      {
        id: 'a81d4f02-6c3b-4e9a-b7d5-0f2e8c6a4b19',
        name: 'Obsidian 插件',
        added: '2026-12-01 09:30',
        lastUsed: null,
        today: { requests: 0, texts: 0, seconds: 0 },
      },
    ],
    models: [{ name: 'Qwen3-VL-Embedding-2B', kind: 'embedding' }],
    error: null,
    added: null,
  });
});

test('添好程序的回话带着它的密钥；能用的模型几个都列出来；端口被占的写为什么', () => {
  const added = parseSharing(samples.sharingAdded);
  expect(added?.added).toEqual({ id: ID, key: KEY });
  expect(added?.models).toEqual([
    { name: 'Qwen3-VL-Embedding-2B', kind: 'embedding' },
    { name: 'Qwen3-ASR-1.7B-8bit', kind: 'transcription' },
  ]);
  expect(parseSharing(samples.sharingTaken)?.error).toBe('端口 17862 被别的程序占着，别的程序暂时用不了 himind 的本地模型');
  expect(parseProgramKey(samples.programKey)).toEqual({ id: ID, key: KEY });
});

test('写得不对整个算读不懂（防：读一半、设置页画出缺字段的程序）', () => {
  expect(parseSharing({ ...samples.sharing, on: 'yes' })).toBeNull();
  expect(parseSharing({ ...samples.sharing, models: ['Qwen3-VL-Embedding-2B'] })).toBeNull();
  expect(parseSharing({ ...samples.sharing, programs: [{ id: ID, name: '记忆系统' }] })).toBeNull();
  expect(parseSharing({ ...samples.sharing, added: { id: ID } })).toBeNull();
  expect(parseProgramKey({ id: ID })).toBeNull();
});

test('网页发给外框的那几条和样例一样（正文照字段比；编号不比）', () => {
  const sent: { id: number; body?: string }[] = [];
  const transport: Transport = { post: (message) => sent.push(message as { id: number; body?: string }), listen: () => {} };
  const shell = createShell(transport);
  void shell.settings.sharing();
  void shell.settings.changeSharing({ on: true });
  void shell.settings.changeSharing({ add: '记忆系统' });
  void shell.settings.changeSharing({ remove: ID });
  void shell.settings.programKey(ID);
  const plain = (message: { id: number; body?: string }) => ({
    ...message,
    id: 0,
    ...(message.body !== undefined && { body: JSON.parse(message.body) as unknown }),
  });
  const web = samples.webToShell;
  // 第一条是外框一接上就说的 ready
  expect(sent.slice(1).map(plain)).toEqual([web.requestSharing, web.turnSharingOn, web.addProgram, web.removeProgram, web.requestProgramKey].map(plain));
});
