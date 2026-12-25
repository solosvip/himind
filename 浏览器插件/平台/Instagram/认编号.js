(() => {
  "use strict";

  // Instagram 帖子的编号就是网址里那一段（Instagram这条线第 05 张）：/p/<编号>/ 帖子页，/reel/<编号>/ 短视频页，
  // /reels/<编号>/ 整屏上下刷的那一页，前面都可能带着作者的账号（/<账号>/p/<编号>/）。
  // 页面那一层（页面数据.js）和插件那一层（帖子数据.js、帖子保存界面.js）都用，两边各装一份。
  const CODE = /^[A-Za-z0-9_-]{5,60}$/;
  const KINDS = new Set(["p", "reel", "reels", "tv"]);

  /** 网址里的帖子编号；不是一条帖子的（主页、快拍、精选、/reels/audio/ 这种配乐页）是空的 */
  function codeOf(url) {
    let parts;
    try {
      parts = new URL(url, "https://www.instagram.com").pathname.split("/").filter(Boolean);
    } catch {
      return "";
    }
    const at = KINDS.has(parts[0]) ? 0 : KINDS.has(parts[1]) ? 1 : -1;
    const code = at < 0 ? "" : parts[at + 1] || "";
    return CODE.test(code) && code !== "audio" ? code : "";
  }

  globalThis.HimindInsCode = Object.freeze({ CODE, codeOf });
})();
