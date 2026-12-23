import { describe, expect, it } from 'vitest';
import type { Backfill } from '../../bridge';
import { backfillLine, durationText, missingText, planQuestion, removeQuestion, singlesCheck } from './backfillState';

const none = { images: 0, videos: 0, bytes: 0, seconds: 0 };
const idle: Backfill = { phase: 'idle', done: 0, total: 0, seconds: 0, restUntil: null, missing: none };
const now = new Date('2026-11-21T08:00:00Z');

describe('补下载那一行和两个弹窗（媒体下载第 02 张）', () => {
  it('没在补：未下载的写几张几个、约多大、慢速约多久，带「立即下载」，灰点；都下了写「已全部下载」、绿勾；关着下载不显示', () => {
    const missing = { ...idle, missing: { images: 3230, videos: 0, bytes: 969_000_000, seconds: 11_690 } };
    expect(backfillLine(missing, true, now)).toEqual({ label: '3,230 张图片未下载', desc: '约 969 MB，慢速下载预计需约 3 小时', mark: 'idle', progress: null, action: 'start' });
    expect(backfillLine(idle, true, now)).toMatchObject({ label: '图片和视频', desc: '已全部下载', tone: 'success', mark: 'done', action: null });
    // 防：总开关关着，还写「已全部下载」
    expect(backfillLine(idle, false, now)).toBeNull();
  });

  it('在补：几件里下了几件、进度条；在下说约还要多久和为什么慢，在歇说多久后接着，暂停了说点哪个接着', () => {
    const running: Backfill = { ...idle, phase: 'running', done: 1000, total: 4000, seconds: 9000 };
    expect(backfillLine(running, true, now)).toMatchObject({ label: '正在下载 · 1,000 / 4,000', mark: 'progress', progress: 25, action: 'pause' });
    expect(backfillLine(running, true, now)?.desc).toMatch(/^预计还需约 3 小时；同一网站每个间隔 1～3 秒，每 1000 个暂停 8～13 分钟/);
    const resting: Backfill = { ...running, phase: 'resting', restUntil: new Date(now.getTime() + 12 * 60_000) };
    expect(backfillLine(resting, true, now)?.desc).toMatch(/^约 12 分钟后继续，预计还需约 3 小时/);
    expect(backfillLine(resting, false, now)?.label).toBe('正在下载 · 1,000 / 4,000');
    expect(backfillLine({ ...running, phase: 'paused' }, true, now)).toMatchObject({ label: '已暂停 · 1,000 / 4,000', desc: '还需约 3 小时，继续后将从暂停处下载', mark: 'attention', action: 'resume' });
  });

  it('几张几个、约多久：是 0 的不说，不写到分秒', () => {
    expect(missingText({ images: 0, videos: 12 })).toBe('12 个视频');
    expect(missingText({ images: 2, videos: 1 })).toBe('2 张图片、1 个视频');
    expect([30, 1500, 7200, 400_000].map(durationText)).toEqual(['不到 1 分钟', '约 25 分钟', '约 2 小时', '约 5 天']);
  });

  it('两个弹窗：补下载写清多少张、多大、多久，数字单独排；删不删写清能释放多少和后果', () => {
    const plan = planQuestion({ images: 3230, videos: 30, bytes: 1_200_000_000, seconds: 11_690 }, 'X', '图片和视频');
    expect(plan.title).toBe('下载 X 以前未保存的图片和视频？');
    // 防：数字埋在句子里（待定第 35 张：要点单独排）
    expect(plan.facts).toEqual([['图片', '3,230 张'], ['视频', '30 个'], ['大小', '约 1.2 GB'], ['预计用时', '约 3 小时']]);
    // 防：把隔几秒、歇几分钟这种内部规矩写给用户
    expect(plan.detail).not.toMatch(/秒|歇/);
    // 是 0 的那样不列
    expect(planQuestion({ images: 0, videos: 2, bytes: 9_000_000, seconds: 20 }, 'X', '视频').facts.map(([label]) => label)).toEqual(['视频', '大小', '预计用时']);
    const remove = removeQuestion({ bytes: 1_739_000_000, files: 5120, singles: null }, 'X', '视频');
    // 防：只去掉视频的勾，问的却是图片也删（待定第 59 张）
    expect(remove.title).toBe('删除 X 已下载的视频？');
    expect(remove.facts).toEqual([['文件', '5,120 个'], ['可释放', '1.7 GB']]);
    // 防：删了才知道原网站删了的就再也看不到、备份里还有
    expect(remove.detail).toContain('原网站已删除的内容将无法显示');
    expect(remove.detail).toContain('备份中的旧版本仍会保留');
  });

  it('删已下载的时有单独下载的：多一个勾，写几个、多大，勾上后按钮连它们算上；没有的不出勾（下载与导出第 05 张）', () => {
    const local = { bytes: 1_739_000_000, files: 5120, singles: { bytes: 48_000_000, files: 1234 } };
    // 防：按钮上的数把单独下载的也算进去，不勾也像要一起删
    expect(removeQuestion(local, 'X', '图片和视频').confirmLabel).toBe('删除并释放 1.7 GB');
    expect(singlesCheck(local)).toEqual({ label: '同时删除单独下载的 1,234 个（48 MB）', confirmLabel: '删除并释放 1.8 GB' });
    // 防：没有单独下载的也出一个「同时删除单独下载的 0 个」
    expect(singlesCheck({ ...local, singles: null })).toBeNull();
    expect(singlesCheck({ ...local, singles: { bytes: 0, files: 0 } })).toBeNull();
  });
});
