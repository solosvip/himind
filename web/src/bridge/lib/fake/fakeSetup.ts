// 假外框的「第一次打开问资料库放哪」（第 1 段第 36 张）：页面地址带 ?first 时，套在假外框外面，照真外框（LibrarySetup）那样——
// 网页说 ready 时叫它出第一屏（给「文稿」里那个）；定下之前后台不在：不说后台在不在，网页要东西一律回「后台没开」；
// 点「开始使用」（只认给网页看过的位置）以后像真外框那样连上后台（说 agent online），之后原样交给里面的假外框。
// 检查用 window.__fakeSetup 排好面板依次回什么（null 是点了取消），看最后记下的是哪。
import type { LibraryOffer, Outgoing } from '../protocol';
import type { Transport } from '../shell';

export interface FakeSetupControls {
  /** 点「更换位置」时面板依次回什么；没排的当点了取消 */
  picks: (LibraryOffer | null)[];
  /** 点「开始使用」记下的位置；还没定是 null */
  used: string | null;
}

declare global {
  interface Window {
    __fakeSetup?: FakeSetupControls;
  }
}

const SUGGESTED: LibraryOffer = { path: '/Users/me/Documents/himind资料库', shown: '文稿 › himind资料库', cloud: null };

export function fakeFirstRun(inner: Transport): Transport {
  if (!new URLSearchParams(location.search).has('first')) return inner;
  const controls: FakeSetupControls = { picks: [], used: null };
  window.__fakeSetup = controls;
  const offered = new Set([SUGGESTED.path]);
  let receive: (raw: unknown) => void = () => {};
  // 外框的回话总是晚一拍到（和里面的假外框一样）
  const deliver = (message: unknown) => setTimeout(() => receive(message), 0);
  const reply = (id: number, status: number, body: unknown) => deliver({ type: 'response', id, status, body });

  const answer = (message: Extract<Outgoing, { type: 'library' }>) => {
    if (controls.used !== null) return reply(message.id, 409, { error: '资料库的位置已设置' });
    if (message.action === 'pick') {
      const next = controls.picks.shift() ?? null;
      if (next) offered.add(next.path);
      return reply(message.id, 200, next);
    }
    if (!offered.has(message.path)) return reply(message.id, 400, { error: '所选位置与刚才显示的位置不一致，请重新选择' });
    controls.used = message.path;
    reply(message.id, 200, { path: message.path });
    // 真外框这时登记后台、连上：连上了才说后台在
    deliver({ type: 'agent', online: true });
  };

  return {
    ...inner,
    post(message) {
      if (message.type === 'library') return answer(message);
      if (controls.used === null && message.type === 'request') return reply(message.id, 0, { error: '无法连接后台' });
      // 和真外框一样：setup 排在 active 前面
      if (message.type === 'ready' && controls.used === null) deliver({ type: 'setup', library: SUGGESTED });
      inner.post(message);
    },
    listen(listener) {
      receive = listener;
      // 定下之前后台不在：里面的假外框说的后台在不在、有新东西都不交
      inner.listen((raw) => {
        const type = (raw as { type?: unknown }).type;
        if (controls.used === null && (type === 'agent' || type === 'changed' || type === 'kb')) return;
        listener(raw);
      });
    },
  };
}
