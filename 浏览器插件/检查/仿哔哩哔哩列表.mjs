// 仿哔哩哔哩的动态列表（/feed，真站是 t.bilibili.com 首页和 space.bilibili.com/<编号>/dynamic），给 仿哔哩哔哩页面.mjs 用。
// 一条几层怎么叠、多大照 2026-12-24 在两种真页面上量的：.bili-dyn-list__item > .bili-dyn-item（数据在它的 __vue__.data），
// 底下 .bili-dyn-item__footer（616×50，几格两头分匀、右边留 20）里三格 .bili-dyn-item__action（104×50），图标 18、字 13 离图标 4。
// 开头七条：图文、专栏、视频、转发、直播、番剧更新，和一条全文要不到的图文。列表里图文、专栏只有开头一截，全文向读接口要。
// biliMore(几条, 从第几号起) 是往下滚加新的；biliPut(编号) 再来一条存过的；biliAway()、biliBack() 是网页把第一条拿下又放回来；
// biliReuse() 是同一块地方换成另一条。
import { readFileSync } from "node:fs";
import { forwarded } from "./转发页面数据.mjs";

const samples = JSON.parse(readFileSync(new URL("../../app/Tests/Samples/BiliCollect.json", import.meta.url), "utf8"));
/** 编号都另起：别的段存过的不算在这里 */
export const FEED = Object.freeze({
  draw: "900000000000000011", column: "900000000000000012", video: "900000000000000013", forward: "900000000000000014",
  live: "900000000000000015", series: "900000000000000016", lost: "900000000000000017", bvid: "BV1Feed00001",
});

const cut = (text) => ({ type: "MAJOR_TYPE_OPUS", opus: { title: null, pics: [], summary: { text, has_more: true, rich_text_nodes: [] } } });
const one = (id_str, type, major) => ({ id_str, type, visible: true, basic: {}, modules: { module_dynamic: { desc: null, major } } });
const forward = structuredClone(samples.forward.raw);
forward.opus.id_str = FEED.forward;
const ITEMS = [
  one(FEED.draw, "DYNAMIC_TYPE_DRAW", cut("只有开头一截")),
  one(FEED.column, "DYNAMIC_TYPE_ARTICLE", cut("专栏的开头一截")),
  one(FEED.video, "DYNAMIC_TYPE_AV", { type: "MAJOR_TYPE_ARCHIVE", archive: { bvid: FEED.bvid, title: "编的视频" } }),
  forwarded(forward),
  one(FEED.live, "DYNAMIC_TYPE_LIVE_RCMD", { type: "MAJOR_TYPE_LIVE_RCMD", live_rcmd: { content: "{}" } }),
  one(FEED.series, "DYNAMIC_TYPE_PGC_UNION", { type: "MAJOR_TYPE_PGC", pgc: { title: "编的番剧" } }),
  one(FEED.lost, "DYNAMIC_TYPE_DRAW", cut("全文要不到")),
];

export const FEED_STYLE = `
.bili-dyn-list { width: 724px; }
.bili-dyn-item { box-sizing: border-box; width: 724px; margin-bottom: 8px; padding: 20px 20px 0 88px; border-radius: 6px; background: #fff; }
.bili-dyn-content { height: 60px; }
.bili-dyn-item__footer { display: flex; justify-content: space-between; box-sizing: border-box; height: 50px; padding-right: 20px;
  font: 16px/16px "PingFang SC", sans-serif; }
.bili-dyn-item__action { position: relative; width: 104px; height: 50px; }
.bili-dyn-action { display: flex; align-items: center; height: 50px; font-size: 13px; line-height: 13px; color: var(--text2); }
.bili-dyn-action svg { width: 18px; height: 18px; margin-right: 4px; }`;

export const FEED_SCRIPT = `(() => {
  const ITEMS = ${JSON.stringify(ITEMS)};
  const icon = '<svg viewBox="0 0 18 18"><circle cx="9" cy="9" r="7" fill="none" stroke="currentColor"/></svg>';
  const cell = (words) => '<div class="bili-dyn-item__action"><div class="bili-dyn-action">' + icon + words + '</div></div>';
  const draw = (data) => {
    const place = document.createElement('div');
    place.className = 'bili-dyn-list__item';
    place.innerHTML = '<div class="bili-dyn-item"><div class="bili-dyn-content"></div><div class="bili-dyn-item__footer">'
      + cell('转发') + cell('4') + cell('66') + '</div></div>';
    place.firstElementChild.__vue__ = { data };
    return place;
  };
  document.body.style.background = '#f1f2f3';
  document.body.innerHTML = '<div id="app"><div class="bili-dyn-list"></div></div>';
  const list = document.querySelector('.bili-dyn-list');
  const more = (id_str) => ({ id_str, type: 'DYNAMIC_TYPE_DRAW', basic: {}, modules: { module_dynamic: { major: null } } });
  // 真站上动态比页面晚画出来
  setTimeout(() => { list.append(...ITEMS.map(draw)); window.biliReady = true; }, 300);
  window.biliMore = (count, from) => {
    list.append(...Array.from({ length: count }, (_, k) => draw(more(String(910000000000000000n + BigInt(from + k))))));
    return true;
  };
  window.biliPut = (id) => { list.append(draw(more(id))); return true; };
  let away = null;
  window.biliAway = () => { away = list.firstElementChild; away.remove(); return true; };
  window.biliBack = () => { list.prepend(away); return true; };
  window.biliReuse = () => {
    const item = list.lastElementChild.firstElementChild;
    item.__vue__ = { data: more('910000000000009999') };
    item.querySelector('.bili-dyn-content').append(document.createElement('i'));
    return true;
  };
})();`;
