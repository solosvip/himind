// 仿哔哩哔哩的首页（/）和搜索结果（/all）：封面一张张排着，给 仿哔哩哔哩页面.mjs 用。一张卡片几层怎么叠、多大、哪层归哪层照 2026-12-24 在真页面上看的：
//   .bili-video-card > .bili-video-card__wrap > a[href] > .bili-video-card__image（relative，层级 1）
//     > .bili-video-card__image--wrap（右上角「稍后再看」层级 9；自动预览 .v-inline-player 层级 1）、.bili-video-card__mask（层级 2，点不着）
// 首页的链接是整个网址，搜索结果的是 // 开头、末尾带斜杠。混着的广告、直播、番剧、课程不该放按钮；搜索里还有没填好的空卡。
// 鼠标停在 image--wrap 上才出「稍后再看」、放预览，离开就收（真站是 mouseenter、mouseleave）。
// 先由服务器画好、网页再接管：加 ?mounted=0 时检查叫 biliMount() 才接管；接管以前插进去的东西多了，记在 __torn（真站会当成对不上，拿掉重画）。
// biliMore() 往下翻出一张；biliSwap() 是「换一换」（卡片全换新的）；biliReuse(第几张, BV 号) 是同一张卡片换成别的视频。
// 点下去真要跳走的记在 __opened（检查里不真跳）。
export const COVER_STYLE = `
.cards { display: flex; flex-wrap: wrap; gap: 20px; }
.bili-video-card { position: relative; width: 248px; line-height: 20px; }
.bili-video-card__image { position: relative; z-index: 1; height: 140px; border-radius: 6px; background: #f4f4f4; }
.bili-video-card__image--wrap { height: 100%; }
.bili-video-card__cover { display: block; width: 100%; height: 100%; }
.bili-video-card__mask { position: absolute; z-index: 2; inset: 0; pointer-events: none; }
.bili-watch-later--wrap { position: absolute; z-index: 9; top: 8px; right: 8px; }
.bili-watch-later { width: 28px; height: 28px; border-radius: 6px; background: rgba(33, 33, 33, .8); }
.v-inline-player { position: absolute; z-index: 1; inset: 0; background: #234; }`;

export const COVER_SCRIPT = `(() => {
  const search = location.pathname === '/all';
  const here = (path) => (search ? '//' + location.host + path + '/' : location.origin + path);
  const card = (href) => '<div class="bili-video-card"><div class="bili-video-card__wrap">'
    + '<a class="bili-video-card__image--link" target="_blank" href="' + href + '"><div class="bili-video-card__image">'
    + '<div class="bili-video-card__image--wrap"><div class="bili-watch-later--wrap"><div class="bili-watch-later" style="display:none"></div></div>'
    + '<picture class="bili-video-card__cover"></picture><div class="v-inline-player" style="display:none"></div></div>'
    + '<div class="bili-video-card__mask"></div></div></a>'
    + '<div class="bili-video-card__info"><a href="' + href + '">编的标题</a></div></div></div>';
  const video = (bvid) => card(here('/video/' + bvid));
  const others = ['https://cm.bilibili.com/cm/api/fees/pc/sync/v2?msg=x', 'https://live.bilibili.com/1000',
    here('/bangumi/play/ep1'), here('/cheese/play/ep1')];
  const blank = '<div class="bili-video-card"><div class="bili-video-card__skeleton"></div></div>';
  const wake = (root) => {
    for (const wrap of root.querySelectorAll('.bili-video-card__image--wrap')) {
      const show = (yes) => { for (const name of ['.bili-watch-later', '.v-inline-player']) wrap.querySelector(name).style.display = yes ? '' : 'none'; };
      wrap.addEventListener('mouseenter', () => show(true));
      wrap.addEventListener('mouseleave', () => show(false));
    }
  };
  const add = (html) => {
    const box = document.createElement('div');
    box.innerHTML = html;
    wake(box);
    document.querySelector('.cards').append(...box.children);
    return true;
  };
  document.body.innerHTML = '<div id="app"><div class="cards">' + video('BV1Cover0001') + video('BV1Cover0002') + others.map(card).join('')
    + (search ? blank : '') + '</div></div>';
  const drawn = document.querySelectorAll('.cards *').length;
  window.__opened = [];
  // 没人拦的到最外面替它拦下、记一笔；半路被拦住没传上来、又没说「不跳」的，等这一下走完再看，也记一笔（这时真跳走了）
  document.addEventListener('click', (event) => {
    const link = event.target.closest('a[href]');
    if (link && !event.defaultPrevented) { event.preventDefault(); window.__opened.push(link.href); }
  });
  window.addEventListener('click', (event) => {
    if (event.target.closest('a[href]')) setTimeout(() => { if (!event.defaultPrevented) window.__opened.push('真跳了'); });
  }, true);
  window.biliMount = () => {
    window.__torn = document.querySelectorAll('.cards *').length - drawn;
    document.getElementById('app').__vue_app__ = {};
    wake(document);
    document.body.append(document.createElement('i')); // 真站接管以后页面还在变
    return true;
  };
  window.biliMore = (bvid) => add(video(bvid));
  window.biliSwap = (bvid) => { document.querySelector('.cards').replaceChildren(); return add(video(bvid)); };
  window.biliReuse = (index, bvid) => {
    for (const link of document.querySelectorAll('.bili-video-card')[index].querySelectorAll('a')) link.href = here('/video/' + bvid);
    return true;
  };
  window.biliReady = true;
  if (!new URLSearchParams(location.search).has('mounted')) window.biliMount();
})();`;
