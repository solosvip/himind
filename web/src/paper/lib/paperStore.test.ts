// 现在铺哪种纸（第 1 段第 37 张工单）：打开先照上回的画、再以后台为准；改了马上画、存进后台；没存上退回、说为什么
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { Result, Settings, SettingsChange, ShellEvent, WindowShell } from '../../bridge';

const base: Settings = { imageQuality: 80, imageQualityMin: 70, imageQualityMax: 95, imageRatios: [], paper: 'white', paperAlpha: {},
  mediaDownload: { enabled: true, images: ['x'], videos: ['x'] }, mediaSources: [{ id: 'x', images: true, videos: false }], advanced: false, shortcuts: {},
  exportAsk: false, exportFolder: '', wechatLook: 'rows', wechatAutoSave: false, inboxTweetAutoSave: false, xhsAutoSave: false,
  douyinAutoSave: false, redditAutoSave: false, youtubeAutoSave: false, biliAutoSave: false, insAutoSave: false,
  webDot: true, webDotHidden: [], photoFiling: true,
  automatic: { filing: true, intros: true, prompts: true, check: true, drill: true, web: true, pictures: true } };

/** 假外框：读设置、改设置都先压着，检查自己放 */
function fakeShell(start: Partial<Settings> = {}) {
  let remote: Settings = { ...base, ...start };
  const changes: SettingsChange[] = [];
  const waiting: (() => void)[] = [];
  let listener: ((event: ShellEvent) => void) | null = null;
  let offline = false;
  let reject: string | null = null;
  const later = <T,>(answer: () => Result<T>) => new Promise<Result<T>>((resolve) => waiting.push(() => resolve(answer())));
  const shell = {
    subscribe: (fn: (event: ShellEvent) => void) => {
      listener = fn;
      return () => (listener = null);
    },
    settings: {
      read: () => later<Settings>(() => (offline ? { ok: false, reason: 'offline', message: '无法连接后台' } : { ok: true, value: remote })),
      change: (change: SettingsChange) => {
        changes.push(change);
        return later<Settings>(() => {
          if (reject) return { ok: false, reason: 'failed', message: reject };
          remote = { ...remote, ...(change.paper && { paper: change.paper }), paperAlpha: { ...remote.paperAlpha, ...change.paperAlpha } };
          return { ok: true, value: remote };
        });
      },
    },
  } as unknown as WindowShell;
  return {
    shell,
    changes,
    /** 把压着的回话都放了 */
    flush: async () => {
      while (waiting.length) waiting.shift()!();
      await new Promise((resolve) => setTimeout(resolve, 0));
    },
    agentOnline: () => listener?.({ type: 'agent', online: true }),
    setOffline: (on: boolean) => (offline = on),
    rejectWith: (message: string | null) => (reject = message),
  };
}

let stored: Map<string, string>;
beforeEach(() => {
  stored = new Map();
  vi.stubGlobal('localStorage', { getItem: (k: string) => stored.get(k) ?? null, setItem: (k: string, v: string) => void stored.set(k, v) });
  vi.resetModules();
});
afterEach(() => vi.unstubAllGlobals());

const store = () => import('./paperStore');

test('打开：先照上回记在本机的画（不闪白纸），后台回了以它为准，再记回本机', async () => {
  stored.set('himind.paper', JSON.stringify({ paper: 'mi', alphas: { mi: 40 } }));
  const s = await store();
  const fake = fakeShell({ paper: 'blue', paperAlpha: { mi: 60 } });
  s.startPaper(fake.shell);
  const peek = s.paperState;
  expect(peek()).toMatchObject({ paper: 'mi', alphas: { mi: 40 }, loaded: false });
  await fake.flush();
  expect(peek()).toMatchObject({ paper: 'blue', alphas: { mi: 60 }, loaded: true });
  expect(JSON.parse(stored.get('himind.paper')!)).toEqual({ paper: 'blue', alphas: { mi: 60 } });
});

test('本机什么都没记（第一次打开、记的东西坏了）：白纸', async () => {
  stored.set('himind.paper', '{坏的');
  const s = await store();
  expect(s.paperState()).toMatchObject({ paper: 'white', alphas: {}, loaded: false });
});

test('后台没读到之前点了也不算（防：改了一下，后台的回话一到又被冲回去）；后台开了再要', async () => {
  const s = await store();
  const fake = fakeShell({ paper: 'mi' });
  fake.setOffline(true);
  s.startPaper(fake.shell);
  await fake.flush();
  s.choosePaper('blue');
  expect(s.paperState()).toMatchObject({ paper: 'white', loaded: false });
  expect(fake.changes).toEqual([]);
  fake.setOffline(false);
  fake.agentOnline();
  await fake.flush();
  expect(s.paperState()).toMatchObject({ paper: 'mi', loaded: true });
});

test('选纸：马上画上，存进后台；没存上退回后台记着的那种，说为什么', async () => {
  const s = await store();
  const fake = fakeShell();
  s.startPaper(fake.shell);
  await fake.flush();
  s.choosePaper('mi');
  expect(s.paperState().paper).toBe('mi');
  expect(fake.changes).toEqual([{ paper: 'mi' }]);
  await fake.flush();
  expect(s.paperState()).toMatchObject({ paper: 'mi', problem: null });

  fake.rejectWith('资料库写不进去');
  s.choosePaper('blue');
  expect(s.paperState().paper).toBe('blue');
  await fake.flush();
  expect(s.paperState()).toMatchObject({ paper: 'mi', problem: '保存失败：资料库写不进去' });
});

test('拖不透明度：每一帧都画、不存；松手才存这一种纸的', async () => {
  const s = await store();
  const fake = fakeShell({ paper: 'mi' });
  s.startPaper(fake.shell);
  await fake.flush();
  s.dragAlpha('mi', 70);
  s.dragAlpha('mi', 50);
  expect(s.paperState().alphas).toEqual({ mi: 50 });
  expect(fake.changes).toEqual([]);
  s.commitAlpha('mi', 45);
  expect(fake.changes).toEqual([{ paperAlpha: { mi: 45 } }]);
  await fake.flush();
  expect(s.paperState()).toMatchObject({ alphas: { mi: 45 }, problem: null });
});

test('存着的时候接着改：一回存完接着存下一回；后台回话到的时候正拖着，不把拖着的冲回去', async () => {
  const s = await store();
  const fake = fakeShell({ paper: 'mi' });
  s.startPaper(fake.shell);
  await fake.flush();
  s.commitAlpha('mi', 40);
  s.commitAlpha('white', 60);
  s.choosePaper('white');
  // 第二、三回等第一回存完才发，并成一回
  expect(fake.changes).toEqual([{ paperAlpha: { mi: 40 } }]);
  await fake.flush();
  expect(fake.changes.at(-1)).toEqual({ paperAlpha: { white: 60 }, paper: 'white' });
  s.dragAlpha('white', 35);
  await fake.flush();
  expect(s.paperState()).toMatchObject({ paper: 'white', alphas: { mi: 40, white: 35 } });
});
