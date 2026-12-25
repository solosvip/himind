// 假后台的「开始使用」清单（第 1 段第 36 张第二件）：检查用 window.__fakeShell.settings.start 摆哪几件做了、关没关掉，看网页发了什么。
// 平常关着（假后台当成一个都设好了的人，各页的截图里侧栏不多这一行）；地址带 ?start 时开着。真后台照资料库里记着的算，这里不跟着算。
import { START_KEYS, START_PATH, type StartKey } from '../startProtocol';

export interface FakeStartControls {
  done: Record<StartKey, boolean>;
  hidden: boolean;
  /** 收到的关掉、再打开的正文 */
  changes: unknown[];
}

type Reply = { status: number; body: unknown };

export function fakeStart(): { controls: FakeStartControls; routes: Record<string, Record<string, (body: string | undefined) => Reply>> } {
  const controls: FakeStartControls = {
    done: { plugin: true, phone: false, github: false, backup: false, ai: true, old_tweets: false, semantic: false },
    hidden: !new URLSearchParams(location.search).has('start'),
    changes: [],
  };
  const state = () => ({ items: START_KEYS.map((key) => ({ key, done: controls.done[key] })), hidden: controls.hidden });
  const change = (body: string | undefined): Reply => {
    let parsed: unknown;
    try {
      parsed = JSON.parse(body ?? '');
    } catch {
      return { status: 400, body: { error: '正文要写 {"hidden": true}' } };
    }
    const hidden = (parsed as { hidden?: unknown } | null)?.hidden;
    if (typeof hidden !== 'boolean') return { status: 400, body: { error: '正文要写 {"hidden": true}' } };
    controls.changes.push(parsed);
    controls.hidden = hidden;
    return { status: 200, body: state() };
  };
  return { controls, routes: { [START_PATH]: { GET: () => ({ status: 200, body: state() }), PUT: change } } };
}
