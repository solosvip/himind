// 「导入旧推文」那一行在各个阶段说的话（importState.ts）：每一步都说清在做什么、导了多少、出了事怎么办。
import { describe, expect, test } from 'vitest';
import type { OldTweetsImport } from '../../bridge';
import { importLine } from './importState';

const base: OldTweetsImport = { phase: 'idle', path: null, done: 0, total: 0, added: 0, existing: 0, unreadable: 0, paused: false, message: null };
const at = (patch: Partial<OldTweetsImport>) => importLine({ ...base, ...patch });

describe('导入旧推文那一行', () => {
  test('没导过：说从哪导、导成什么样、旧库不动，能点（防：不知道选哪个文件、怕旧库被改）', () => {
    expect(at({})).toEqual({
      label: '从旧的推文保存服务导入', desc: '选择旧服务的数据库文件（通常名为 twitter.db）', mark: 'idle', progress: null, action: 'start',
    });
  });

  test('正在导：几个对话里过了几个、添了几条，能暂停；暂停了说怎么接着', () => {
    expect(at({ phase: 'running', done: 1234, total: 19323, added: 1200, existing: 34 })).toEqual({
      label: '正在导入旧推文：1,234 / 19,323 个对话', desc: '已添加 1,200 条，34 条已在 himind 中，未作改动；导入期间可正常使用',
      mark: 'progress', progress: (1234 / 19323) * 100, action: 'pause',
    });
    expect(at({ phase: 'running', done: 5, total: 10, paused: true })).toMatchObject({ desc: '已暂停。点「继续导入」从暂停处继续', mark: 'attention', action: 'resume', progress: 50 });
    expect(at({ phase: 'running', total: 0 }).progress).toBe(0);
  });

  test('导完了：说添了几条；有读不懂的标黄说跳过了几个，没有就是绿的；能再点一次导旧服务后来存的', () => {
    expect(at({ phase: 'done', done: 3, total: 3, added: 3 })).toEqual({
      label: '旧推文导入完成', desc: '已添加 3 条。旧服务之后保存的内容可再次导入，仅添加新增部分', tone: 'success', mark: 'done', progress: null, action: 'start',
    });
    expect(at({ phase: 'done', added: 19000, existing: 4, unreadable: 2 })).toMatchObject({
      desc: '已添加 19,000 条，4 条已在 himind 中，未作改动，2 个对话无法读取，已跳过。旧服务之后保存的内容可再次导入，仅添加新增部分', tone: 'warn', mark: 'attention',
    });
  });

  test('停住了：标红说为什么、再点接着（防：停了不知道导没导完、要不要从头来）', () => {
    expect(at({ phase: 'failed', message: '无法读取文件：/Users/me/twitter.db' })).toEqual({
      label: '导入中断', desc: '无法读取文件：/Users/me/twitter.db。再次导入将从中断处继续', tone: 'error', mark: 'failed', progress: null, action: 'start',
    });
  });
});
