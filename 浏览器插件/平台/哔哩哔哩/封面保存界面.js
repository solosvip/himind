(() => {
  "use strict";

  // 哔哩哔哩封面上的保存按钮（哔哩哔哩这条线第 04 张）：首页、搜索结果的视频封面，左上角一颗白色圆钮，鼠标停在封面上才出现；
  // 存过的一直显示蓝勾。样子和位置是用户在小样里定的（2026-12-23，问答台 20261223-003901-2e82），和右上角的「稍后再看」左右对称。
  // 放进封面里面（不是叠在外面）：停在按钮上时封面还算停着，自动预览、「稍后再看」不会一下子没了；点击由按钮自己拦下，不会打开视频。
  // 广告、直播、番剧、课程的封面不放：链接不是 /video/BV…。
  // 封面先由服务器画好、网页再接管，接管以前不往里插东西（见 页面数据.js 的 cards）；往下翻、「换一换」、翻页出来的照样放。
  const video = globalThis.HimindBiliVideo;
  const Button = globalThis.HimindSaveButton;
  const flow = globalThis.HimindBiliSave;
  const COVER = ".bili-video-card__image--wrap";
  /** 网页还没接管时隔多久再看；页面开了这么久还认不出接管的记号（哔哩哔哩换了写法）就照放 */
  const RETRY = 300;
  const PATIENCE = 12000;

  /** 接管过一次就不用再问：后来的卡片都是网页自己画的 */
  let mounted = false;
  let pending = false;
  let retry = 0;
  /** 封面 → 上回看到的链接和认出的编号：几百张封面里只有新的、换了链接的才重认 */
  const known = new WeakMap();

  function schedule() {
    if (pending) return;
    pending = true;
    requestAnimationFrame(place);
  }

  /** 这张封面是哪条视频；不是视频的是空的 */
  function idOf(cover) {
    const href = cover.closest("a[href]")?.href || "";
    const seen = known.get(cover);
    if (seen?.href === href) return seen.id;
    const id = video.directOf(href)?.bvid || "";
    known.set(cover, { href, id });
    return id;
  }

  function ready() {
    mounted ||= video.ask(document)?.cards === true || performance.now() >= PATIENCE;
    return mounted;
  }

  function place() {
    pending = false;
    for (const cover of document.querySelectorAll(COVER)) {
      const id = idOf(cover);
      const mine = Button.childOf(cover);
      // 卡片被网页拿下又放回来的，中间存过没有对一下
      if (mine && mine.dataset.himindId === id) {
        flow.sync(mine);
        continue;
      }
      // 网页拿同一张卡片换成了别的视频
      mine?.remove();
      if (!id) continue;
      if (!ready()) {
        clearTimeout(retry);
        retry = setTimeout(schedule, RETRY);
        return;
      }
      cover.append(flow.makeButton(id, { cover: true }));
    }
  }

  new MutationObserver(schedule).observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ["href"] });
  schedule();
})();
