// 哔哩哔哩单元测试共用：一个装好页面那一层和插件那一层脚本的假页面（播放地址、字幕、评论三份单元测试用）。
import { load } from "./vm装载.mjs";

const PAGE = ["网页请求", "播放地址", "字幕单子", "评论", "页面数据", "视频数据", "字幕"].map((name) => `平台/哔哩哔哩/${name}.js`);

/** answers 是网页自己去要东西时照地址回的，inPage 是网页自带的那一份播放地址；网页的要法有 fetch、XMLHttpRequest 两种 */
export function page({ inPage = null, answers = () => ({}) } = {}) {
  const listeners = new Map();
  const document = {
    addEventListener: (type, listener) => listeners.set(type, [...(listeners.get(type) || []), listener]),
    removeEventListener: (type, listener) => listeners.set(type, (listeners.get(type) || []).filter((one) => one !== listener)),
    dispatchEvent: (event) => (listeners.get(event.type) || []).forEach((listener) => listener(event)),
    querySelector: () => null,
  };
  class CustomEvent {
    constructor(type, options) {
      Object.assign(this, { type, detail: options?.detail });
    }
  }
  class XMLHttpRequest {
    responseType = "";
    #loaded = [];
    addEventListener(type, listener) {
      if (type === "load") this.#loaded.push(listener);
    }
    open(method, url) {
      this.url = url;
    }
    send() {
      const body = answers(this.url);
      this.response = this.responseType === "json" ? body : JSON.stringify(body);
      Object.defineProperty(this, "responseText", { get: () => {
        if (this.responseType === "json") throw new Error("这时不能读 responseText");
        return this.response;
      } });
      this.#loaded.forEach((listener) => listener());
    }
  }
  const fetch = async (url) => {
    const text = JSON.stringify(answers(String(url?.url ?? url)));
    return { clone: () => ({ json: async () => JSON.parse(text) }), json: async () => JSON.parse(text) };
  };
  const context = load(["通用/协议.js", ...PAGE], { document, CustomEvent, URL, XMLHttpRequest, AbortSignal, fetch, setTimeout,
    location: { pathname: "/video/BV1Fake00002", href: "https://www.bilibili.com/video/BV1Fake00002" } });
  context.__playinfo__ = inPage;
  return { context, document, video: context.HimindBiliVideo, captions: context.HimindBiliCaptions };
}

/** 等网页要来的那一份记完 */
export const rest = () => new Promise((resolve) => setTimeout(resolve, 0));
