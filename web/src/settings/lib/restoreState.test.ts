// 「从备份还原」那一行在各个阶段说的话（restoreState.ts）：每一步都说清在做什么、要不要等、出了事怎么办。
import { describe, expect, test } from 'vitest';
import type { Restore } from '../../bridge';
import { isRestoring, restoreLine } from './restoreState';

const now = new Date('2026-11-20T10:00:00');
const base: Restore = { phase: 'idle', blocked: null, snapshotTime: null, done: 0, total: 0, paused: false, message: null, mismatched: null, fraction: null };
const at = (patch: Partial<Restore>) => restoreLine({ ...base, ...patch }, now);

describe('从备份还原那一行', () => {
  test('空的资料库：问是不是换了新 Mac，能点；不空：说为什么不能（防：不知道还原放在哪、点了才知道不行）', () => {
    expect(at({})).toEqual({ label: '更换 Mac 后还原', desc: '从以前的备份还原收藏和设置', mark: 'idle', progress: null, action: 'start' });
    const blocked = at({ blocked: '资料库中已有 3 条收藏。从备份还原仅适用于空资料库（如更换 Mac 时）' });
    expect(blocked).toMatchObject({ label: '从备份还原', desc: '仅适用于空资料库，如更换 Mac 时' });
  });

  test('拿回数据库：有进度，说后台会重开一下；重开时说马上回来、这一页自己刷新（防：后台一断以为坏了）', () => {
    expect(at({ phase: 'database', fraction: 0.4 })).toEqual({ label: '正在还原列表和设置', desc: '还原后 himind 后台将重新启动，需要几秒钟', mark: 'progress', progress: 40, action: null });
    expect(at({ phase: 'restart' })).toMatchObject({ label: 'himind 后台正在重新启动', mark: 'busy', progress: null, action: null });
  });

  test('下文件：几条里下了几条、能暂停；暂停了说怎么接着；断了标黄说为什么', () => {
    expect(at({ phase: 'files', done: 1234, total: 3456 })).toEqual({
      label: '正在下载收藏中的文件：1,234 / 3,456 条', desc: '下载完成前也可正常使用；打开尚未下载的收藏时将优先下载', mark: 'progress', progress: (1234 / 3456) * 100, action: 'pause',
    });
    const paused = at({ phase: 'files', done: 1, total: 4, paused: true });
    expect(paused).toMatchObject({ desc: '已暂停。点「继续下载」继续', mark: 'attention', action: 'resume' });
    expect(paused.tone).toBeUndefined();
    const unplugged = at({ phase: 'files', done: 1, total: 4, message: '找不到 /Volumes/T7/himind备份：外接硬盘未连接，连接后将继续下载' });
    expect(unplugged).toMatchObject({ desc: '找不到 /Volumes/T7/himind备份：外接硬盘未连接，连接后将继续下载', tone: 'warn', mark: 'attention', action: 'pause' });
    expect(at({ phase: 'files', total: 0 }).progress).toBe(0);
  });

  test('做完：都对说用的哪一份、几条都核对过；有对不上的标黄说几个、是哪几个；没成标红说为什么、能再点', () => {
    expect(at({ phase: 'done', total: 3456, mismatched: 0, snapshotTime: new Date('2026-11-19T09:00:00') })).toMatchObject({
      label: '还原完成', desc: '使用 昨天 9:00 的备份：3,456 条收藏已全部下载并逐一核对', tone: 'success', mark: 'done', action: null,
    });
    expect(at({ phase: 'done', total: 4, mismatched: 2, message: '不一致的文件：收藏/a.md、收藏/b.md' })).toMatchObject({
      label: '还原完成，2 个文件不一致', desc: '不一致的文件：收藏/a.md、收藏/b.md', tone: 'warn',
    });
    expect(at({ phase: 'failed', message: '此备份中没有数据库，请选择其他备份后重试' })).toMatchObject({ label: '还原失败', tone: 'error', mark: 'failed', action: 'start' });
  });

  test('哪几步算正在还原（这期间别的备份按钮点不了）', () => {
    expect((['idle', 'database', 'restart', 'files', 'verify', 'done', 'failed'] as const).filter((phase) => isRestoring({ ...base, phase }))).toEqual([
      'database', 'restart', 'files', 'verify',
    ]);
  });
});
