// 桥（桥.mjs）塞进网页最前面的一小段：装出 himind 外框给网页留的那个口子，网页就当自己在 himind 的窗口里，走的是正式那条路。
// 只在 Linux 上的全链路检查里有，不打进应用。装原版的框里也塞这一段，框里只做第一件。
(() => {
  // —— 一、himind:// 开头的地址浏览器不认：真去要的时候换成桥的地址，网页读回来还是原样
  const home = `${location.protocol}//127.0.0.1:${location.port}/himind/`;
  const frameHome = `${location.protocol}//localhost:${location.port}/himind/`; // 原版的框换个主机名：和窗口自己的网页不同源，谁也碰不到谁
  const outside = (at) => {
    if (typeof at !== 'string' || !at.startsWith('himind://')) return at;
    const rest = at.slice('himind://'.length);
    return (rest.startsWith('page/') ? frameHome : home) + rest;
  };
  const inside = (at) => {
    if (typeof at !== 'string') return at;
    for (const one of [home, frameHome]) if (at.startsWith(one)) return `himind://${at.slice(one.length)}`;
    return at;
  };
  const wrap = (type, name) => {
    const own = Object.getOwnPropertyDescriptor(type.prototype, name);
    Object.defineProperty(type.prototype, name, {
      ...own,
      get() { return inside(own.get.call(this)); },
      ...(own.set ? { set(at) { own.set.call(this, outside(at)); } } : {}),
    });
  };
  const top = window === window.parent;
  if (top) {
    for (const type of [HTMLImageElement, HTMLMediaElement, HTMLSourceElement, HTMLIFrameElement]) wrap(type, 'src');
    for (const type of [HTMLImageElement, HTMLMediaElement]) wrap(type, 'currentSrc');
    wrap(HTMLVideoElement, 'poster');
    const { setAttribute, getAttribute } = Element.prototype;
    const addresses = new Set(['src', 'poster']);
    Element.prototype.setAttribute = function (name, value) {
      setAttribute.call(this, name, addresses.has(name) ? outside(value) : value);
    };
    Element.prototype.getAttribute = function (name) {
      const value = getAttribute.call(this, name);
      return addresses.has(name) ? inside(value) : value;
    };
  }

  // —— 二、装原版的框：外框在网页画完时放进去的那一段（page-frame.js），由桥写在 himindFrame 里
  if (!top) {
    addEventListener('DOMContentLoaded', () => window.himindFrame?.());
    document.currentScript.remove();
    return;
  }
  // 框里报上来的图写的是桥的地址，先换回原样再给网页
  const restore = (value) => {
    if (typeof value !== 'object' || value === null) return inside(value);
    for (const key of Object.keys(value)) value[key] = restore(value[key]);
    return value;
  };
  addEventListener('message', (event) => restore(event.data));

  // —— 三、和外框说话。说的话一句接一句送，先后不乱；接上桥以后才开口
  const ask = window.fetch.bind(window);
  const tell = (path, what) => ask(`/__bridge/${path}`, { method: 'POST', body: JSON.stringify(what) });
  const line = new EventSource('/__bridge/listen');
  let turn = new Promise((ready) => line.addEventListener('open', ready, { once: true }));
  const post = (message) => {
    const said = JSON.stringify(message); // 当场抄一份：送出去之前网页可能又改了它
    turn = turn.then(() => ask('/__bridge/say', { method: 'POST', body: said })).catch(() => {});
  };
  window.webkit = { messageHandlers: { himind: { postMessage: post } } };
  window.__himindBridge = true;

  // —— 四、检查口交来的式子在这里算，和真外框一样（WebController.evaluate）
  const evaluate = async ({ id, expression }) => {
    let answer;
    try {
      answer = { id, json: JSON.stringify(await (0, eval)(expression)) ?? null };
    } catch (error) {
      answer = { id, error: String(error) };
    }
    await tell('result', answer);
  };
  line.addEventListener('message', (event) => {
    const { receive, job } = JSON.parse(event.data);
    if (receive) window.__himind?.receive(receive);
    if (job) evaluate(job);
  });
  addEventListener('error', (event) => tell('trouble', { text: `${event.message}（${event.filename}:${event.lineno}）` }));
  // 视频放不起来的原因界面自己吞掉了（不打扰用户），查的时候要看得到
  const { play } = HTMLMediaElement.prototype;
  HTMLMediaElement.prototype.play = function () {
    const playing = play.call(this);
    playing.catch((error) => tell('trouble', { text: `视频没放起来：${error.name} ${error.message}` }));
    return playing;
  };
  addEventListener('unhandledrejection', (event) => tell('trouble', { text: String(event.reason?.stack ?? event.reason) }));
})();
