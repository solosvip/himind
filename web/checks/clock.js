// 网页检查里的「今天」定在 2026-12-30：后台浏览器每开一页，先跑这一份，再跑网页自己的（AGENT_BROWSER_INIT_SCRIPTS，browserCheck.sh 交过去）。
// 编的收藏都写着 2026 年的日子，今天一跨年，去年的日期全带上「2026年」，写着几月几日的检查一夜之间全红（2027-01-01）；
// 主线那一边的截图存着接着用，是哪天拍的也跟着变。只挪日子：几点几分、时区照机器的，时间照样往前走。
// 要看跨年以后是什么样子，地址带上 ?today=2027-01-03（knowledgeText.sh、articles.sh 各有一段）。
(() => {
  const Real = Date;
  const asked = (() => { try { return new URLSearchParams(location.search).get('today'); } catch { return null; } })();
  const [year, month, day] = (/^\d{4}-\d{2}-\d{2}$/.test(asked ?? '') ? asked : '2026-12-30').split('-').map(Number);
  const here = new Real();
  const ahead = new Real(year, month - 1, day, here.getHours(), here.getMinutes(), here.getSeconds(), here.getMilliseconds()) - here;
  // 原来取时间的那个先抓在手里：有的检查自己还会再拨一回 Date.now（partsHelpers.js），回头去问它就互相叫个没完
  const clock = Real.now.bind(Real), now = () => clock() + ahead;
  Real.now = now;
  const Day = new Proxy(Real, {
    construct: (real, given, made) => Reflect.construct(real, given.length ? given : [now()], made),
    apply: () => new Real(now()).toString(),
  });
  Real.prototype.constructor = Day;
  globalThis.Date = Day;
})();
