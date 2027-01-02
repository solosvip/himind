// 窗口现在用的那份键：打开先照上回的用、再以后台为准；改了马上生效、存进后台；没存上退回、说为什么
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { Result, Settings, SettingsChange, ShellEvent, WindowShell } from '../../bridge';

const base: Settings = { imageQuality: 80, imageQualityMin: 70, imageQualityMax: 95, imageRatios: [], paper: 'white', paperAlpha: {},
  mediaDownload: { enabled: true, images: [], videos: [] }, mediaSources: [], advanced: false, shortcuts: {},
  exportAsk: false, exportFolder: '', wechatLook: 'rows', wechatAutoSave: false, inboxTweetAutoSave: false, xhsAutoSave: false,
  douyinAutoSave: false, redditAutoSave: false, youtubeAutoSave: false, biliAutoSave: false, insAutoSave: false,
  webDot: true, webDotHidden: [], photoFiling: true,
  automatic: { filing: true, intros: true, prompts: true, check: true, drill: true, web: true, pictures: true } };

/** 假外框：改设置先压着，检查自己放 */
function fakeShell(shortcuts: Record<string, string>, online = true) {
  let remote: Settings = { ...base, shortcuts };
  const changes: SettingsChange[] = [];
  const waiting: ((ok: boolean) => void)[] = [];
  const listeners: ((event: ShellEvent) => void)[] = [];
  const state = { online };
  const shell = {
    settings: {
      read: async (): Promise<Result<Settings>> => (state.online ? { ok: true, value: remote } : { ok: false, reason: 'offline', message: '' }),
      change: (change: SettingsChange) =>
        new Promise<Result<Settings>>((resolve) => {
          changes.push(change);
          waiting.push((ok) => {
            if (ok) remote = { ...remote, shortcuts: { ...change.shortcuts } };
            resolve(ok ? { ok: true, value: remote } : { ok: false, reason: 'offline', message: '' });
          });
        }),
    },
    subscribe: (listener: (event: ShellEvent) => void) => {
      listeners.push(listener);
      return () => {};
    },
  } as unknown as WindowShell;
  return { shell, changes, settle: (ok: boolean) => waiting.shift()!(ok), come: () => { state.online = true; for (const one of listeners) one({ type: 'agent', online: true } as ShellEvent); } };
}

const tick = () => new Promise((resolve) => setTimeout(resolve));
let cache: Record<string, string>;
beforeEach(() => {
  cache = {};
  vi.stubGlobal('localStorage', { getItem: (key: string) => cache[key] ?? null, setItem: (key: string, value: string) => void (cache[key] = value) });
  vi.resetModules();
});
afterEach(() => vi.unstubAllGlobals());

test('打开先照上回改过的用，后台记着的不一样就以后台为准；本机记的是坏的当没改过', async () => {
  cache['himind.shortcuts'] = '{"star":"KeyG"}';
  const store = await import('./keyStore');
  expect(store.listActionFor('KeyG')).toBe('star');
  store.startShortcuts(fakeShell({ read: 'KeyH' }).shell, () => {});
  await tick();
  expect(store.listActionFor('KeyH')).toBe('read');
  expect(store.listActionFor('KeyS')).toBe('star');
  expect(cache['himind.shortcuts']).toBe('{"read":"KeyH"}');
  vi.resetModules();
  cache['himind.shortcuts'] = '[坏的';
  expect((await import('./keyStore')).listActionFor('KeyS')).toBe('star');
});

test('后台这会儿没开：改过的键照样管用；开了再问', async () => {
  // 防：后台没起来时快捷键全变回默认的
  cache['himind.shortcuts'] = '{"star":"KeyG"}';
  const store = await import('./keyStore');
  const fake = fakeShell({ star: 'KeyH' }, false);
  store.startShortcuts(fake.shell, () => {});
  await tick();
  expect(store.listActionFor('KeyG')).toBe('star');
  fake.come();
  await tick();
  expect(store.listActionFor('KeyH')).toBe('star');
});

test('改了马上生效，只把改过的存进后台；存着的时候又改了，接着存后来那一份', async () => {
  const store = await import('./keyStore');
  const fake = fakeShell({});
  store.startShortcuts(fake.shell, () => {});
  await tick();
  store.assignKey('star', 'cmd+KeyF');
  expect([store.keyText('star'), store.keyText('find')]).toEqual(['⌘F', undefined]);
  store.assignKey('read', 'KeyH');
  expect(fake.changes).toEqual([{ shortcuts: { star: 'cmd+KeyF', find: '' } }]);
  fake.settle(true);
  await tick();
  expect(fake.changes[1]).toEqual({ shortcuts: { star: 'cmd+KeyF', find: '', read: 'KeyH' } });
  expect(store.keyText('read')).toBe('H');
  fake.settle(true);
  await tick();
  const old = store.resetKeys();
  expect(store.keyText('find')).toBe('⌘F');
  store.restoreKeys(old);
  expect([store.keyText('star'), store.keyText('find')]).toEqual(['⌘F', undefined]);
});

test('没存上：退回后台记着的那样，说为什么', async () => {
  // 防：看着改好了，关掉再开又变回去
  const store = await import('./keyStore');
  const fake = fakeShell({ read: 'KeyH' });
  const said: string[] = [];
  store.startShortcuts(fake.shell, (problem) => said.push(problem));
  await tick();
  store.assignKey('star', 'KeyG');
  fake.settle(false);
  await tick();
  expect(store.listActionFor('KeyG')).toBeNull();
  expect([store.keyText('star'), store.keyText('read')]).toEqual(['S', 'H']);
  expect(said).toEqual(['无法连接后台，未能保存快捷键']);
});
