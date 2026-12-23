// 普通网页的小圆钮不碍事（网页这条线第 04 张）：让到哪、拖到哪（位置.js），关掉哪些网站记在哪、himind 没开时怎么办（小圆钮设置.js）。
// 真拖、真右键在 网页端到端.sh。
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const read = (file) => readFileSync(new URL(`../${file}`, import.meta.url), "utf8");
const plain = (value) => JSON.parse(JSON.stringify(value));

const page = vm.createContext({});
for (const file of ["通用/视觉令牌.js", "平台/网页/位置.js"]) vm.runInContext(read(file), page);
const { clear, within } = page.HimindDotPlace;
const at = (taken, height = 800) => clear({ taken, height, from: 132 });

test("右边没东西：平时的地方；够不着小圆钮的不管", () => {
  assert.equal(at([]), 132);
  assert.equal(at([{ top: 720, bottom: 780 }]), 132);
  assert.equal(at([{ top: 0, bottom: 64 }]), 132);
});

test("网站自己角上有一列按钮：挪到它上面、隔 12；上面还有一样就再往上", () => {
  assert.equal(at([{ top: 560, bottom: 760 }]), 252);
  assert.equal(at([{ top: 560, bottom: 600 }, { top: 620, bottom: 760 }]), 252);
});

test("占了大半个窗口的侧栏、弹窗不让；要让到很高才放得下的，留在平时的地方", () => {
  assert.equal(at([{ top: 0, bottom: 800 }]), 132);
  assert.equal(at([{ top: 230, bottom: 700 }]), 132);
});

test("拖出窗口的拉回来，整颗留在窗口里", () => {
  assert.deepEqual([within(-50, 800), within(5000, 800), within(300, 40)], [12, 748, 12]);
});

/** 装起「在哪些网站上关了」那一份：saved 是插件存着的，answer 是 himind 回的（null 是没开） */
function keeper(saved, answer) {
  const box = { webDot: saved };
  const asked = [];
  const storage = { local: { get: async (key) => plain({ [key]: box[key] }), set: async (fresh) => void Object.assign(box, plain(fresh)) } };
  const context = vm.createContext({ chrome: { storage } });
  for (const file of ["通用/协议.js", "小圆钮设置.js"]) vm.runInContext(read(file), context);
  const himind = { answer };
  const request = async (path, body) => {
    asked.push([path, plain(body.hide)]);
    return himind.answer ? { kind: "ok", data: himind.answer(body.hide) } : { kind: "connection" };
  };
  return { box, asked, himind, update: (hide) => context.HimindWebDot.update(request, hide) };
}

test("himind 开着：照它回的记下", async () => {
  const { box, asked, update } = keeper(undefined, () => ({ status: "ok", on: false, hidden: ["juejin.cn"] }));
  await update();
  assert.deepEqual(asked, [["/v1/dot", []]]);
  assert.deepEqual(box.webDot, { on: false, hidden: ["juejin.cn"], pending: [] });
});

test("himind 没开时关掉一个网站：网页上当场就关，先攒着；himind 开了一起交，不会又冒出来", async () => {
  const { box, asked, himind, update } = keeper({ on: true, hidden: ["juejin.cn"], pending: [] }, null);
  await update("sspai.com");
  assert.deepEqual(box.webDot, { on: true, hidden: ["juejin.cn", "sspai.com"], pending: ["sspai.com"] });
  await update();
  assert.deepEqual(box.webDot.hidden, ["juejin.cn", "sspai.com"]);
  himind.answer = (hide) => ({ status: "ok", on: true, hidden: [...hide, "juejin.cn"] });
  await update();
  assert.deepEqual(asked.at(-1), ["/v1/dot", ["sspai.com"]]);
  assert.deepEqual(box.webDot, { on: true, hidden: ["sspai.com", "juejin.cn"], pending: [] });
});

test("两个网页同时关：两个都记下（防：后写的把先写的盖掉）", async () => {
  const hidden = new Set();
  const { box, update } = keeper(undefined, (hide) => {
    for (const site of hide) hidden.add(site);
    return { status: "ok", on: true, hidden: [...hidden] };
  });
  await Promise.all([update("a.com"), update("b.com")]);
  assert.deepEqual(box.webDot.hidden.sort(), ["a.com", "b.com"]);
});
