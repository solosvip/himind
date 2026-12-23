(() => {
  "use strict";

  // 抖音图文作品页的页面流（抖音这条线第 06 张）：装在页面自己那一层（MAIN），页面数据.js 要的时候来读。
  // 直接打开的图文作品页（/note/<编号>，拿 /video/<编号> 打开也会跳过来）不另去要作品详情：作品写在网页自己带的页面流里
  // （self.__pace_f，一串 [1, "<一段字>"]，拼起来是一行行「<编号>:<JSON>」），字段是驼峰写法——awemeId、authorInfo、stats、
  // images[].urlList……（2026-12-17 在真页面上核对，录下的放在 项目测试文件/抖音调研/图文/）。
  // 这里照编号找出那一条，改成列表请求里那种写法（aweme_id、author、statistics、images[].url_list……）：后台只认那一种（DouyinAweme）。
  // 只读不改，页面流里没有、读不懂的就当没有（答 null），绝不影响抖音本身。名字挂在页面那一层上，抖音的脚本看得到也用不着。
  const ID = /^\d{8,25}$/;
  // 页面流里这两样的名字和列表请求里的不一样；别的都是驼峰改成下划线（urlList → url_list）
  const RENAMED = Object.freeze({ authorInfo: "author", stats: "statistics" });
  // 页面流里写成这个的就是没有
  const MISSING = "$undefined";
  // 作品一条几百个字段、套十来层；再深的不是作品，不往下找
  const DEPTH = 16;

  const snakeKey = (key) => RENAMED[key] || key.replace(/[A-Z]/g, (letter) => "_" + letter.toLowerCase());

  /** 驼峰写法整份改成下划线写法；写成 "$undefined" 的去掉 */
  function snake(value, depth = 0) {
    if (depth > DEPTH) return null;
    if (Array.isArray(value)) return value.map((one) => snake(one, depth + 1));
    if (!value || typeof value !== "object") return value;
    const out = {};
    for (const [key, one] of Object.entries(value)) {
      if (one !== MISSING) out[snakeKey(key)] = snake(one, depth + 1);
    }
    return out;
  }

  /** 页面流里的那一条（驼峰写法）：编号对得上、有作者，带图或视频；外面包着它的那一层也写着编号，但没有作者，不算 */
  function find(value, id, depth = 0) {
    if (depth > DEPTH || !value || typeof value !== "object") return null;
    if (!Array.isArray(value) && value.awemeId === id && value.authorInfo && typeof value.authorInfo === "object"
      && (value.images || value.video)) return value;
    for (const one of Array.isArray(value) ? value : Object.values(value)) {
      const found = find(one, id, depth + 1);
      if (found) return found;
    }
    return null;
  }

  /** 照编号在页面流（self.__pace_f）里找那一条，改成列表请求那种写法；没有是 null */
  function read(pace, id) {
    if (!ID.test(String(id)) || !Array.isArray(pace)) return null;
    const text = pace.map((one) => (Array.isArray(one) && typeof one[1] === "string" ? one[1] : "")).join("");
    const mark = `"awemeId":"${id}"`;
    if (!text.includes(mark)) return null;
    for (const line of text.split("\n")) {
      if (!line.includes(mark)) continue;
      try {
        const found = find(JSON.parse(line.slice(line.indexOf(":") + 1)), id);
        if (found) return snake(found);
      } catch {
        // 这一行不是 JSON（页面流里还有别的写法）：看下一行
      }
    }
    return null;
  }

  globalThis.HimindDouyinStream = Object.freeze({ read, snake });
})();
