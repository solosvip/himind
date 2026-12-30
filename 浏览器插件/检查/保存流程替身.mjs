// 插件小测试共用：保存流程（通用/保存流程.js）的替身环境——按钮、提示、插件后台都换成记下来的假货（单元测试.mjs、自动保存单元测试.mjs）。
import { load, plain } from "./vm装载.mjs";

export function flowHarness({ reply, runtimeId = "extension", session = new Map() }) {
  // 默认每条内容自成一条收藏；需要时测试里传自己的 keyOf。
  // 提示带按钮的（「打开 himind」），按钮记在 actions 里，测试里点它；打开的链接记在 opened 里。
  const toasts = [];
  const actions = [];
  const opened = [];
  const sent = [];
  const buttons = [];
  const channels = [];
  const backs = [];
  const FakeButton = {
    create(id, { onActivate }) {
      const button = { dataset: { himindId: id }, activate: () => onActivate(button) };
      buttons.push(button);
      return button;
    },
    setState(button, state) {
      button.dataset.state = state;
    },
    forId: (id) => buttons.filter((button) => button.dataset.himindId === id),
    all: () => buttons,
  };
  class FakeChannel {
    constructor() {
      this.posted = [];
      channels.push(this);
    }
    postMessage(message) {
      this.posted.push(message);
    }
  }
  const chrome = {
    runtime: {
      id: runtimeId,
      lastError: null,
      sendMessage(message, callback) {
        sent.push(plain(message));
        // reply 可以回一个 Promise：模拟插件后台等了一会儿才说没连上
        Promise.resolve().then(() => reply(message)).then(callback);
      },
    },
  };
  // 几秒以后才再问的（himind 没连上）：不为它吊着，小测试查完就能走
  const later = (run, ms) => {
    const timer = setTimeout(run, ms);
    if (ms > 1000) timer.unref();
    return timer;
  };
  const context = load(["通用/协议.js", "通用/保存流程.js"], {
    chrome,
    window: { setTimeout: later, clearTimeout },
    document: {
      visibilityState: "visible",
      addEventListener: (name, run) => name === "visibilitychange" && backs.push(run),
      createElement: () => ({ href: "", click() { opened.push(this.href); } }),
    },
    // 这个标签页的 sessionStorage（自动保存记「这一篇存过了」）：同一个 Map 传给两回，就是同一个标签页刷新了
    sessionStorage: { getItem: (name) => session.get(name) ?? null, setItem: (name, value) => session.set(name, String(value)) },
    BroadcastChannel: FakeChannel,
    HimindSaveButton: FakeButton,
    HimindToast: {
      toast: (message, kind, action) => {
        toasts.push([message, kind]);
        actions.push(action || null);
      },
    },
  });
  /** 切走又回到这个标签页 */
  const back = () => backs.forEach((run) => run());
  return { flowApi: context.HimindSaveFlow, toasts, actions, opened, sent, channels, back };
}

export const ok = (status) => ({ kind: "ok", data: { status, collected_ids: [] } });
export const prepareOk = (id, action) => ({
  key: id,
  memberIds: [id],
  updatedText: `已重新抓取 ${id}`,
  payload: { version: 2, source: "x", action, root: { kind: "tweet", id, url: "" }, raw: { conversation_id: id, tweets: [{ rest_id: id }] } },
  savedText: `已保存 ${id}`,
});
/** 等到 done() 是真的；等满 5 秒算没过 */
export async function until(done) {
  for (let turn = 0; turn < 500; turn += 1) {
    if (done()) return;
    await new Promise((resolve) => setTimeout(resolve, 10));
  }
  throw new Error(`等了 5 秒没等到：${done}`);
}
export const collects = (sent) => sent.filter((message) => message.type === "himind:collect");
