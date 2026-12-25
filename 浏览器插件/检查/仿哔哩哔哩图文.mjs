// 仿哔哩哔哩的专栏、动态页（/opus/<编号>）和动态的老地址（/<编号>，真站是 t.bilibili.com/<编号>），给 仿哔哩哔哩页面.mjs 用。
// 右边竖着那一列几层怎么叠、多大、哪层归哪层照 2026-12-24 在真页面上量的：
//   opus：.right-sidebar-wrap（fixed，1086,180）> .side-toolbar（static）> .side-toolbar__box（白底、圆角 6、12px 6px）> 几格 .side-toolbar__action
//   （46×42、隔 16，图标 24、字 12/14 离图标 4；专栏五格、动态四格），和 .side-toolbar__bottom（fixed，贴窗口底 20，每颗 58×58：专栏两颗、动态一颗）
//   老地址：.sidebar-wrap（absolute，1048,252）> .side-toolbar（自己 fixed，三格），那一条动态在 .bili-dyn-item，数据在它的 __vue__.data
// opus 页自带 __INITIAL_STATE__.detail，比插件要的多几样（看的人点没点过赞、装扮、字的样式），插件要挑掉；老地址不带，向读接口要。
// opus 页先由服务器画好、网页再接管：加 ?mounted=0 时检查叫 biliMount() 才接管。老地址上动态比那一列晚画 0.6 秒。
// biliRedraw() 是网页把那一列整个重画（登录前后格数会变）。
import { readFileSync } from "node:fs";
import { FEED } from "./仿哔哩哔哩列表.mjs";
import { COMMENT_SCRIPT } from "./仿哔哩哔哩评论.mjs";
import { forwarded } from "./转发页面数据.mjs";

const samples = JSON.parse(readFileSync(new URL("../../app/Tests/Samples/BiliCollect.json", import.meta.url), "utf8"));
/** 视频动态存的那条视频，编号另起：别的段存过的不算在这里 */
export const OPUS_VIDEO = "BV1Opus00001";
const KINDS = {
  "900000000000000002": { type: "DYNAMIC_TYPE_DRAW" },
  "900000000000000004": { type: "DYNAMIC_TYPE_AV", modules: { module_dynamic: { major: { archive: { bvid: OPUS_VIDEO, title: "编的视频" } } } } },
  // 转发的动态：原动态就是上面那条图文，全文向读接口要
  "900000000000000005": forwarded(samples.forward.raw),
  "900000000000000009": { type: "DYNAMIC_TYPE_LIVE_RCMD", modules: { module_dynamic: { major: { live_rcmd: { content: "{}" } } } } },
};

/** 评论归在哪一处写在这一条自带的 basic 里：专栏是 12 和专栏自己的编号，动态有 11、17 几种（17 用的就是动态那个十八位的编号，读成数字会不准） */
const basic = (name, id) => ({ rid_str: "1", ...samples[name].raw.opus.basic, ...(name === "column" ? {} : { comment_id_str: id }) });

/** 样例里那一条，加上页面上多出来的东西；id 是另起的编号 */
function onPage(name, id_str = samples[name].raw.opus.id_str) {
  const { modules } = samples[name].raw.opus;
  const more = {
    AUTHOR: { avatar: { container_size: { width: 1 } }, decoration_card: null, following: true, jump_url: "//space.bilibili.com/100000001" },
  };
  return {
    id_str, type: name === "column" ? 1 : 0, basic: basic(name, id_str),
    modules: [...structuredClone(modules).map((module) => {
      const kind = module.module_type.slice("MODULE_TYPE_".length);
      const field = `module_${kind.toLowerCase()}`;
      if (kind === "STAT") for (const one of Object.values(module[field])) Object.assign(one, { status: true, forbidden: false, hidden: false });
      if (kind === "CONTENT") for (const one of module[field].paragraphs) one.format = { align: 0, indent: null };
      return { ...module, [field]: { ...module[field], ...more[kind] } };
    }), { module_type: "MODULE_TYPE_BOTTOM", module_bottom: { share_info: { title: "编的" } } }],
  };
}
/** 自动保存那一步另用一个编号，内容和动态那一条一样 */
const OPUS_AUTO = "900000000000000006";
const PAGES = Object.fromEntries([onPage("dynamic"), onPage("column"), onPage("dynamic", OPUS_AUTO),
  onPage("dynamic", FEED.draw), { ...onPage("column", FEED.column), basic: { comment_type: 12, comment_id_str: "30000012" } }].map((one) => [one.id_str, one]));

/** 读接口 opus/detail 回的：图文有 item，视频、转发的动态没有 */
export const opusReply = (id) => (PAGES[id] ? { code: 0, data: { item: PAGES[id] } } : { code: 0, data: { item: null, fallback: { type: 1, id } } });

export const OPUS_STYLE = `
.opus-detail { width: 708px; margin: 32px 0 0 325px; min-height: 1600px; }
.right-sidebar-wrap { position: fixed; left: 1086px; top: 180px; z-index: 10; width: 58px; }
.sidebar-wrap { position: absolute; left: 1048px; top: 252px; }
.sidebar-wrap .side-toolbar { position: fixed; }
.side-toolbar__box { box-sizing: border-box; width: 58px; padding: 12px 6px; border-radius: 6px; background: rgb(255, 255, 255); }
.side-toolbar__action { display: flex; flex-direction: column; align-items: center; width: 46px; height: 42px; color: rgb(148, 153, 160); }
.side-toolbar__action + .side-toolbar__action { margin-top: 16px; }
.side-toolbar__action svg { width: 24px; height: 24px; color: rgb(97, 102, 109); }
.side-toolbar__action__text { margin-top: 4px; font-size: 12px; line-height: 14px; }
.side-toolbar__bottom { position: fixed; bottom: 20px; }
.side-toolbar__btn { width: 58px; height: 58px; margin-top: 6px; border-radius: 6px; background: rgb(255, 255, 255); }`;

export const OPUS_SCRIPT = `(() => {
  const PAGES = ${JSON.stringify(PAGES)};
  const KINDS = ${JSON.stringify(KINDS)};
  const old = !location.pathname.startsWith('/opus/');
  const id = location.pathname.split('/').at(-1);
  const detail = PAGES[id];
  const names = old ? ['like', 'forward', 'comment']
    : detail.type === 1 ? ['like', 'coin', 'favorite', 'forward', 'comment'] : ['like', 'favorite', 'forward', 'comment'];
  const cell = (name) => '<div class="side-toolbar__action ' + name + '"><svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9.25" fill="none"'
    + ' stroke="currentColor" stroke-width="1.5"/></svg><div class="side-toolbar__action__text">12</div></div>';
  const column = () => '<div class="side-toolbar"><div class="side-toolbar__box">' + names.map(cell).join('') + '</div><div class="side-toolbar__bottom">'
    + (detail?.type === 1 && !old ? '<div class="side-toolbar__btn">目录</div>' : '') + '<div class="side-toolbar__btn">顶部</div></div></div>';
  document.body.style.background = '#f1f2f3';
  document.body.innerHTML = '<div id="app"><div class="opus-detail"><h1>编的一条</h1></div><div class="' + (old ? 'sidebar-wrap' : 'right-sidebar-wrap')
    + '">' + column() + '</div></div>';
  if (!old) window.__INITIAL_STATE__ = { detail };
  (${COMMENT_SCRIPT})(() => ({ type: detail.basic.comment_type, oid: detail.basic.comment_id_str }));
  const drawn = document.querySelectorAll('.side-toolbar *').length;
  window.biliReady = false;
  window.biliMount = () => {
    window.__torn = document.querySelectorAll('.side-toolbar *').length - drawn;
    for (const one of [document.getElementById('app'), document.querySelector('.side-toolbar')]) one.__vue__ = {};
    window.biliReady = true;
    document.getElementById('app').append(document.createElement('i'));
    return true;
  };
  window.biliRedraw = () => {
    const box = document.querySelector('.side-toolbar').parentElement;
    box.innerHTML = column();
    box.firstElementChild.__vue__ = {};
    return true;
  };
  if (!new URLSearchParams(location.search).has('mounted')) window.biliMount();
  if (old) setTimeout(() => {
    const item = document.createElement('div');
    item.className = 'bili-dyn-item';
    item.__vue__ = { data: { id_str: id, ...KINDS[id] } };
    document.querySelector('.opus-detail').append(item);
  }, 600);
})();`;
