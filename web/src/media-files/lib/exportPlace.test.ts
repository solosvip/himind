// 导出放哪（下载与导出）：打开先照本机记着的写菜单、再以后台为准；问外框时带上设置；每次询问时选了的记下来（下回面板从它打开）；
// 改设置存不进后台退回去、说一声。
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { ExportPlace, PlaceAsk, Result, Settings, SettingsChange, ShellEvent, WindowShell } from '../../bridge';

const base = { exportAsk: false, exportFolder: '' } as Settings;
const toasts: string[] = [];
vi.mock('../../parts', () => ({ showToast: (message: string) => void toasts.push(message) }));

/** 假外框：读设置、改设置照记着的回；问放哪回 answer 摆的那个 */
function fakeShell(start: Partial<Settings> = {}) {
  let remote: Settings = { ...base, ...start };
  const changes: SettingsChange[] = [];
  const asked: PlaceAsk[] = [];
  let listener: ((event: ShellEvent) => void) | null = null;
  let reject: string | null = null;
  let answer: ExportPlace | null = { path: '/Volumes/T7/导出', downloads: false, fellBack: false };
  const shell = {
    subscribe: (fn: (event: ShellEvent) => void) => {
      listener = fn;
      return () => (listener = null);
    },
    settings: {
      read: async (): Promise<Result<Settings>> => ({ ok: true, value: remote }),
      change: async (change: SettingsChange): Promise<Result<Settings>> => {
        changes.push(change);
        if (reject) return { ok: false, reason: 'failed', message: reject };
        remote = { ...remote, exportAsk: change.exportAsk ?? remote.exportAsk, exportFolder: change.exportFolder ?? remote.exportFolder };
        return { ok: true, value: remote };
      },
    },
    exports: {
      place: async (how: PlaceAsk): Promise<Result<ExportPlace | null>> => {
        asked.push(how);
        return { ok: true, value: answer };
      },
    },
  } as unknown as WindowShell;
  return {
    shell,
    changes,
    asked,
    settle: () => new Promise((resolve) => setTimeout(resolve, 0)),
    agentOnline: () => listener?.({ type: 'agent', online: true }),
    setRemote: (next: Partial<Settings>) => (remote = { ...remote, ...next }),
    rejectWith: (message: string | null) => (reject = message),
    answer: (next: ExportPlace | null) => (answer = next),
  };
}

let stored: Map<string, string>;
beforeEach(() => {
  stored = new Map();
  toasts.length = 0;
  vi.stubGlobal('localStorage', { getItem: (k: string) => stored.get(k) ?? null, setItem: (k: string, v: string) => void stored.set(k, v) });
  vi.resetModules();
});
afterEach(() => vi.unstubAllGlobals());

const store = () => import('./exportPlace');

test('打开：先照本机记着的（后台还没回话就点导出也照它走），后台回了以它为准；后台重开了再要一回', async () => {
  stored.set('himind.exportPlace', JSON.stringify({ ask: true, folder: '/Volumes/T7/导出' }));
  const s = await store();
  expect(s.exportSetting()).toEqual({ ask: true, folder: '/Volumes/T7/导出' });
  const fake = fakeShell({ exportAsk: false, exportFolder: '/Users/me/图片' });
  s.startExportPlace(fake.shell);
  await fake.settle();
  expect(s.exportSetting()).toEqual({ ask: false, folder: '/Users/me/图片' });
  expect(JSON.parse(stored.get('himind.exportPlace')!)).toEqual({ ask: false, folder: '/Users/me/图片' });
  fake.setRemote({ exportAsk: true });
  fake.agentOnline();
  await fake.settle();
  expect(s.exportSetting().ask).toBe(true);
});

test('本机什么都没记、记坏了：导出到「下载」、不问', async () => {
  stored.set('himind.exportPlace', '{坏的');
  const s = await store();
  expect(s.exportSetting()).toEqual({ ask: false, folder: '' });
  expect(s.folderName('')).toBe('下载');
  expect(s.folderName('/Volumes/T7/图片 导出/')).toBe('图片 导出');
});

test('问放哪带上设置；不问的不改设置（防：退回「下载」那回把设置里的文件夹冲掉，硬盘插回来也不导进去了）', async () => {
  const s = await store();
  const fake = fakeShell({ exportFolder: '/Volumes/T7/导出' });
  s.startExportPlace(fake.shell);
  await fake.settle();
  fake.answer({ path: '/Users/me/Downloads', downloads: true, fellBack: true });
  expect(await s.placeExport('files')).toEqual({ path: '/Users/me/Downloads', downloads: true, fellBack: true });
  expect(fake.asked).toEqual([{ purpose: 'files', ask: false, folder: '/Volumes/T7/导出' }]);
  expect(s.fellBackText()).toBe('找不到「导出」文件夹，已改为导出到「下载」');
  expect(fake.changes).toEqual([]);
});

test('每次询问：选了别的文件夹记下来（下回面板从它打开），选「下载」记成空字；点了取消什么都不改', async () => {
  const s = await store();
  const fake = fakeShell({ exportAsk: true, exportFolder: '/Volumes/T7/导出' });
  s.startExportPlace(fake.shell);
  await fake.settle();
  fake.answer({ path: '/Users/me/Desktop/新的', downloads: false, fellBack: false });
  await s.placeExport('items');
  await fake.settle();
  expect(fake.changes).toEqual([{ exportAsk: true, exportFolder: '/Users/me/Desktop/新的' }]);
  fake.answer({ path: '/Users/me/Downloads', downloads: true, fellBack: false });
  await s.placeExport('files');
  await fake.settle();
  expect(fake.changes.at(-1)).toEqual({ exportAsk: true, exportFolder: '' });
  fake.answer(null);
  expect(await s.placeExport('files')).toBeNull();
  expect(fake.changes).toHaveLength(2);
  expect(s.exportSetting()).toEqual({ ask: true, folder: '' });
});

test('改设置：马上照改的写，存进后台；存不进退回原来的、说为什么', async () => {
  const s = await store();
  const fake = fakeShell();
  s.startExportPlace(fake.shell);
  await fake.settle();
  await s.setExportSetting({ ask: true, folder: '' });
  expect(s.exportSetting()).toEqual({ ask: true, folder: '' });
  expect(fake.changes).toEqual([{ exportAsk: true, exportFolder: '' }]);
  fake.rejectWith('资料库写不进去');
  const saving = s.setExportSetting({ ask: false, folder: '/Volumes/T7' });
  expect(s.exportSetting()).toEqual({ ask: false, folder: '/Volumes/T7' });
  await saving;
  expect(s.exportSetting()).toEqual({ ask: true, folder: '' });
  expect(toasts).toEqual(['导出位置未能保存：资料库写不进去']);
});

test('还没接上外框（检查里单独画的零件）：当作导出到「下载」，不弹什么', async () => {
  const s = await store();
  expect(await s.placeExport('files')).toEqual({ path: '', downloads: true, fellBack: false });
});
