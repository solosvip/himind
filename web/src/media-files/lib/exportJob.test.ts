// 导出这件活（整条收藏、一个视频的一档）：先问导出放哪再叫后台导；导着隔一会儿问一次，导完右下角说一句、能点开导好的。
// 一个视频的照导出一张图说：导到哪个文件夹、导成什么名字，「在访达中显示」；退回「下载」的连着说找不到哪个。整条的退回时开始就另说一声。
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { ExportPlace, ExportState, ExportVideo, PlaceAsk, Result, Settings, ShellEvent, WindowShell } from '../../bridge';

type Toast = { message: string; actions: { label: string; onClick(): void }[] };
const toasts: Toast[] = [];
/** 问过的（先下载 YouTube 工具？）和这回点哪个 */
const asks: string[] = [];
let agree = true;
vi.mock('../../parts', () => ({
  showToast: (message: string, options: { actions?: Toast['actions'] } = {}) => void toasts.push({ message, actions: options.actions ?? [] }),
  askConfirm: async (options: { title: string }) => (asks.push(options.title), agree),
}));

const idle: ExportState = { phase: 'idle', format: null, folder: null, total: 0, done: 0, missing: 0, saved: [], failures: [], step: null };

/** 假外框：设置里导出到 folder（空字是「下载」）；问放哪回 answer 摆的那个；开始导记下来、回「在导」；state 回 remote 摆的那个 */
function fakeShell(folder: string) {
  let remote: ExportState = idle;
  let answer: ExportPlace | null = { path: '/Users/me/Downloads', downloads: true, fellBack: false };
  let refuse: Result<never> | null = null;
  /** YouTube 工具没下好：没带 tools 的开始不了（YouTube这条线第 09 张） */
  let needTools = false;
  const asked: PlaceAsk[] = [];
  const started: { ids: readonly number[]; format: string; folder: string; video?: ExportVideo; tools?: true }[] = [];
  const revealed: string[] = [];
  const shell = {
    subscribe: (_: (event: ShellEvent) => void) => () => {},
    settings: { read: async (): Promise<Result<Settings>> => ({ ok: true, value: { exportAsk: false, exportFolder: folder } as Settings }) },
    exports: {
      state: async (): Promise<Result<ExportState>> => ({ ok: true, value: remote }),
      place: async (how: PlaceAsk): Promise<Result<ExportPlace | null>> => {
        asked.push(how);
        return { ok: true, value: answer };
      },
      start: async (ids: readonly number[], format: string, folder: string, video?: ExportVideo, tools?: boolean): Promise<Result<ExportState>> => {
        if (refuse) return refuse;
        if (needTools && !tools) return { ok: false, reason: 'tools', message: '导出 YouTube 视频要先下载 YouTube 工具' };
        started.push({ ids, format, folder, ...(video ? { video } : {}), ...(tools ? { tools: true as const } : {}) });
        remote = { ...idle, phase: 'running', format: format as ExportState['format'], folder, total: ids.length };
        return { ok: true, value: remote };
      },
      cancel: async (): Promise<Result<ExportState>> => ({ ok: true, value: (remote = { ...remote, phase: 'cancelled' }) }),
      reveal: async (path: string) => {
        revealed.push(path);
        return { ok: true as const, value: { path } };
      },
    },
  } as unknown as WindowShell;
  return {
    shell,
    asked,
    started,
    revealed,
    finish: (over: Partial<ExportState>) => (remote = { ...remote, phase: 'done', done: remote.total, ...over }),
    answer: (next: ExportPlace | null) => (answer = next),
    refuse: (next: Result<never> | null) => (refuse = next),
    needTools: (next: boolean) => (needTools = next),
  };
}

beforeEach(() => {
  toasts.length = 0;
  asks.length = 0;
  agree = true;
  vi.useFakeTimers();
  vi.stubGlobal('localStorage', { getItem: () => null, setItem: () => {} });
  vi.resetModules();
});
afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

async function started(folder = '') {
  const job = await import('./exportJob');
  const place = await import('./exportPlace');
  const fake = fakeShell(folder);
  place.startExportPlace(fake.shell);
  job.startExportJob(fake.shell);
  await vi.advanceTimersByTimeAsync(0);
  return { job, fake };
}

const video: ExportVideo = { file: '2.mp4', lines: 1080, name: '@amu 2026-10-22' };

test('导出一个视频：照设置问放哪（一个文件），开始时带上哪个视频哪一档；导完说导到哪、叫什么，「在访达中显示」选中它', async () => {
  const { job, fake } = await started();
  job.exportVideo(7, video);
  await vi.advanceTimersByTimeAsync(0);
  expect(fake.asked).toEqual([{ purpose: 'files', ask: false, folder: '' }]);
  expect(fake.started).toEqual([{ ids: [7], format: 'video', folder: '/Users/me/Downloads', video }]);
  expect(toasts).toEqual([]);

  fake.finish({ saved: ['/Users/me/Downloads/@amu 2026-10-22.mp4'] });
  await vi.advanceTimersByTimeAsync(500);
  expect(toasts.map((one) => [one.message, one.actions.map((action) => action.label)])).toEqual([
    ['已导出到「下载」：@amu 2026-10-22.mp4', ['在访达中显示']],
  ]);
  toasts[0]!.actions[0]!.onClick();
  await vi.advanceTimersByTimeAsync(0);
  expect(fake.revealed).toEqual(['/Users/me/Downloads/@amu 2026-10-22.mp4']);
  // 导完不再问（防：一直隔半秒问后台）
  await vi.advanceTimersByTimeAsync(2000);
  expect(toasts).toHaveLength(1);
});

test('设置里的文件夹找不到、退回「下载」：导视频的导完那句连着说找不到哪个；整条的开始时就另说一声', async () => {
  const { job, fake } = await started('/Volumes/T7/导出');
  fake.answer({ path: '/Users/me/Downloads', downloads: true, fellBack: true });
  job.exportVideo(7, video);
  await vi.advanceTimersByTimeAsync(0);
  expect(toasts).toEqual([]);
  fake.finish({ saved: ['/Users/me/Downloads/@amu 2026-10-22 2.mp4'] });
  await vi.advanceTimersByTimeAsync(500);
  expect(fake.asked).toEqual([{ purpose: 'files', ask: false, folder: '/Volumes/T7/导出' }]);
  expect(toasts.map((one) => one.message)).toEqual(['找不到「导出」文件夹，已改为导出到「下载」：@amu 2026-10-22 2.mp4']);

  toasts.length = 0;
  job.exportItems([{ id: 3 }, { id: 4 }], 'markdown');
  await vi.advanceTimersByTimeAsync(0);
  expect(fake.started.at(-1)).toEqual({ ids: [3, 4], format: 'markdown', folder: '/Users/me/Downloads' });
  expect(toasts.map((one) => one.message)).toEqual(['找不到「导出」文件夹，已改为导出到「下载」']);
});

test('每次询问时点了取消：不叫后台导、什么都不说；后台开始不了：说为什么', async () => {
  const { job, fake } = await started();
  fake.answer(null);
  job.exportVideo(7, video);
  await vi.advanceTimersByTimeAsync(0);
  expect(fake.started).toEqual([]);
  expect(toasts).toEqual([]);

  fake.answer({ path: '/Users/me/Downloads', downloads: true, fellBack: false });
  fake.refuse({ ok: false, reason: 'failed', message: '已有导出正在进行，请等待其完成或取消后再试' });
  job.exportVideo(7, video);
  await vi.advanceTimersByTimeAsync(0);
  expect(toasts.map((one) => one.message)).toEqual(['导出失败：已有导出正在进行，请等待其完成或取消后再试']);
  fake.refuse({ ok: false, reason: 'offline', message: '' });
  job.exportVideo(7, video);
  await vi.advanceTimersByTimeAsync(0);
  expect(toasts.at(-1)?.message).toBe('无法连接后台，未能导出');
});

test('任务条上点了取消：说取消了，不再问', async () => {
  const { job, fake } = await started();
  job.exportVideo(7, video);
  await vi.advanceTimersByTimeAsync(0);
  await job.cancelExport();
  expect(toasts.map((one) => one.message)).toEqual(['已取消导出']);
  await vi.advanceTimersByTimeAsync(2000);
  expect(fake.started).toHaveLength(1);
  expect(toasts).toHaveLength(1);
});

test('导的里面有 YouTube 视频、工具没下（YouTube这条线第 09 张）：先问一句，答应了带上 tools 再开始；不答应什么都不导、不出提示条', async () => {
  const { job, fake } = await started();
  fake.needTools(true);
  agree = false;
  job.exportItems([{ id: 7 }], 'media');
  await vi.advanceTimersByTimeAsync(0);
  expect(asks).toEqual(['先下载 YouTube 工具？']);
  expect(fake.started).toEqual([]);
  expect(toasts).toEqual([]);

  agree = true;
  job.exportItems([{ id: 7 }, { id: 8 }], 'markdown');
  await vi.advanceTimersByTimeAsync(0);
  expect(asks).toHaveLength(2);
  expect(fake.started).toEqual([{ ids: [7, 8], format: 'markdown', folder: '/Users/me/Downloads', tools: true }]);
  expect(toasts).toEqual([]);
});
