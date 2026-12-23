# 网页检查：X 列表接 10 万条（第 1 段第 09 张工单第五段网页那一半）。量的是速度：工具/跑检查.sh 的「网页规模」等别的检查都跑完、机器空下来，
# 单独跑 HIMIND_SCALE=100000 zsh web/checks/browserCheck.sh，只跑这一个，用 browserCheck.sh 里的 open_shell。
# 原来在网页第 3 路里和别的几路同时跑，机器挤时快速滚动每帧 92 毫秒、超了门槛（2026-12-02 #289 的 CI），挪出来了。
# 按需跑 100 万条：HIMIND_SCALE=1000000（工具/跑检查.sh 百万条，第 1 段第 38 张工单），下面写的「10 万」「第 9 万多条」跟着变。
# 假外框加 ?many=100000：新原型的推文复制成 10 万条，2019 到 2026 年（多于 1 万条时按比例压紧，一天几十条）。看：开起来只要一段；
# 快速滚动、跨过「接着装」的分界时一帧都不露白、每帧不卡；时间轴点最早一年（第 9 万多条）0.09 秒内到位、到了不跳；一路滚到最早那一条，再滚到最底停得住；
# 滚到最早那条时，页面上的元素和列表的高度和刚打开时差不多（只装着一段，滚得再远内存也不跟着涨）。
# 假外框回话不花时间，量的是网页这一边；后台取 50 条的时间由「后台规模」那条检查守着（v0.4.61：约 10 毫秒），两边加起来是工单要的 0.1 秒。
# 门槛：本机量到跳过去 25～37 毫秒、快速滚动每帧 17～19 毫秒；CI 虚拟机显卡约为真机九成，门槛留了两倍以上的余量。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
many=${HIMIND_SCALE:-100000}
wan="$(( many / 10000 )) 万"
deep="第 $(( many * 9 / 100000 )) 万多条"
open_shell "?many=$many"
sc="$S.listScroller()"
expect "${wan}条：列表和时间轴都出来了" "$S.rows().length > 0 && document.querySelectorAll('.time-rail-tick').length >= 3"
check "开起来只要最新的一段 3000 条，每一行写着一共 ${wan}条" "$S.pages().join() === '/v1/items?source=x&limit=3000' && $S.rows()[0].getAttribute('aria-setsize') === '$many'"
check "编造的 ${wan}条从 2019 年存到 2026 年（防：一路编回几十年前，时间轴上全是用户不会有的年份）" "new Date(window.__fakeShell.items.at(-1).saved_at).getFullYear() === 2019"
# 记下刚打开时页面上有多少个元素、列表多高、网页占多少内存，滚到最早那条时再比
size="(() => ({ nodes: document.getElementsByTagName('*').length, height: $sc.scrollHeight, heap: Math.round((performance.memory?.usedJSHeapSize ?? 0) / 1e6) }))()"
ab eval "window.__size0 = $size; true" >/dev/null

# —— 快速滚动：每帧滚 1000 像素（一秒六万，比触控板最快的一甩还快），从这一段四分之三处往下滚 4 秒，跨过往下接着装的那一下。
# 滚多远看一秒画几帧：本机 4 秒只到第 3055 条，帧一慢就没跨过（待定第 52 张：整套跑到最后页面变慢）。所以 4 秒还没过第 3200 条的接着滚，
# 最多 15 秒；真的接不上（滚到 3000 条就到底）时照样没过
# 每一帧记：离上一帧多久、画着的行有没有盖满列表（没盖满就是露白）
# 量的是真画到屏幕上的那一帧：列表在每一帧画之前（requestAnimationFrame 里）补画，检查也在那时量就量早了，起步那一帧列表还没轮到；
# 等这一帧画完（painted）再量，和眼睛看到的一样
painted="new Promise((done) => requestAnimationFrame(() => { const c = new MessageChannel(); c.port1.onmessage = done; c.port2.postMessage(0); }))"
fast="(async () => {
  const sc = $sc;
  sc.scrollTop = sc.scrollHeight * 0.75;
  await new Promise((f) => setTimeout(f, 500));
  const from = $S.eye().pos, frames = [], t0 = performance.now();
  let last = t0;
  while (performance.now() - t0 < 4000 || ($S.eye().pos <= 3200 && performance.now() - t0 < 15000)) {
    sc.scrollTop += 1000;
    await $painted;
    const now = performance.now(), box = sc.getBoundingClientRect(), rows = $S.rows().map((r) => r.getBoundingClientRect());
    frames.push({ dt: now - last, covered: rows.length > 0 && rows[0].top <= box.top + 1 && rows.at(-1).bottom >= box.bottom - 1 });
    last = now;
  }
  const dts = frames.map((f) => f.dt).sort((a, b) => a - b);
  const blank = frames.filter((f) => !f.covered).length;
  window.__fast = { from, to: $S.eye().pos, blank, p95: Math.round(dts[Math.floor(dts.length * 0.95)]), frames: frames.length };
  return true;
})()"
ab eval "$fast" >/dev/null
fast_report() { print -r -- "  当时：$(ab eval 'JSON.stringify(window.__fast)')"; }
check "快速滚动跨过了这一段的尾巴，往下接着装上了（防：滚到 3000 条就到底，滚不下去）" "window.__fast.from < 3000 && window.__fast.to > 3000" || { fast_report; false; }
check "快速滚动 4 秒，一帧都没露白（防：滚快了看到空白，等一下才画出来）" "window.__fast.blank === 0" || { fast_report; false; }
check "快速滚动每帧不卡：95% 的帧在 40 毫秒内（本机约 18 毫秒）" "window.__fast.p95 <= 40" || { fast_report; false; }
fast_report # 过了也印：下回变慢，翻前几回的记录看得出是慢慢涨的还是突然挤的

# —— 时间轴点最后一根（2019 年那段，第 9 万多条）：按下时读浮条上写的那段时间（窗口高矮不同，最早的可能是「2019年」整年一根，也可能是「2019年6月」），
# 算出那段最新的一条排第几（二分找，算完才开始计时：一百万条时一条条算要一百多毫秒，量的就不是网页了）；量从按下到它停在第一条的位置要多久，再看到了以后画面跳不跳。跳三次取中间那次（CI 机器偶尔忙一下，单次不准）
jump_setup="(() => { const items = window.__fakeShell.items, sc = $sc; const line = () => sc.getBoundingClientRect().top + parseFloat(getComputedStyle(sc).scrollPaddingTop); const j = window.__jump = { want: null, tip: null, t0: null, t1: null, after: [] }; document.querySelector('.time-rail-bar').addEventListener('pointerdown', () => { j.tip = document.querySelector('.time-rail-tip').textContent; const m = j.tip.match(/^(\\d{4})年(?:(\\d+)月)?/); const until = m[2] ? new Date(+m[1], +m[2], 1) : new Date(+m[1] + 1, 0, 1); let low = 0, high = items.length; while (low < high) { const mid = (low + high) >> 1; if (Date.parse(items[mid].saved_at) < until.getTime()) high = mid; else low = mid + 1; } j.want = low + 1; j.t0 = performance.now(); const tick = () => { const e = $S.eye(), off = e ? Math.abs(e.top - line()) : null; if (j.t1 === null && e && e.pos === j.want && off < 1) j.t1 = performance.now(); else if (j.t1 !== null) j.after.push(e && e.pos === j.want && off < 1); if (performance.now() - j.t0 < 1000) requestAnimationFrame(tick); else j.done = true; }; requestAnimationFrame(tick); }, { capture: true, once: true }); return true; })()"
ticks="$S.\$\$('.time-rail-tick')"
tick_xy() { ab eval "(() => { const r = $ticks.at($1).getBoundingClientRect(); return Math.round(r.right - 2) + ' ' + Math.round(r.top + r.height / 2); })()" | tr -d '"'; }
# 挪上去以后等浮条换成那一根的字再按（$2 是浮条开头该写的年份，第一根不用等）：按下时读的就是浮条上的字，页面正忙时画得比按下晚，读到的还是上一根的
# （待定第 66 张：读成了第一根，跳是跳对了，却说没停住）
click_tick() {
  local xy=(${(s: :)$(tick_xy $1)})
  ab mouse move ${xy[1]} ${xy[2]} >/dev/null
  [[ -z ${2-} ]] || ab wait --fn "document.querySelector('.time-rail-tip').textContent.startsWith('$2')" >/dev/null 2>&1 || true
  ab mouse down >/dev/null; ab mouse up >/dev/null
}
ab eval "window.__jumps = []" >/dev/null
for _ in 1 2 3; do
  click_tick 0
  ab mouse move 700 400 >/dev/null
  expect "跳之前先回到最上面" "$sc.scrollTop === 0 && $S.eye()?.pos === 1"
  ab eval "$jump_setup" >/dev/null
  click_tick -1 2019年
  ab wait --fn "window.__jump.done === true" >/dev/null 2>&1 || true
  ab eval "window.__jumps.push({ ms: window.__jump.t1 === null ? null : Math.round(window.__jump.t1 - window.__jump.t0), still: window.__jump.after.every(Boolean), want: window.__jump.want, tip: window.__jump.tip })" >/dev/null
  ab mouse move 700 400 >/dev/null
done
jump_report() { print -r -- "  当时：$(ab eval 'JSON.stringify(window.__jumps)')"; }
check "点最后一根（2019 年那段）：三次都到了那段最新的一条（${deep}），停在第一条的位置" "window.__jumps.length === 3 && window.__jumps.every((j) => j.ms !== null && j.want > $many * 0.9 && j.tip.startsWith('2019年'))" || { jump_report; false; }
check "跳到${deep}：中间那次 90 毫秒内到位（本机约 30 毫秒；加上后台取 50 条约 10 毫秒，在 0.1 秒内）" "window.__jumps.map((j) => j.ms).sort((a, b) => a - b)[1] <= 90" || { jump_report; false; }
check "到了以后画面不跳：之后的每一帧还是那一条、还在第一条的位置（防：先到了又被接着装的那一下推走）" "window.__jumps.every((j) => j.still)" || { jump_report; false; }

# —— 从 2019 年接着一路往下滚到最早那一条：每次滚到底，等接着装的那一段到了再滚
ab eval "(async () => { const sc = $sc; for (let i = 0; i < $many / 1000 && $S.rows().at(-1)?.getAttribute('aria-posinset') !== '$many'; i++) { sc.scrollTop = sc.scrollHeight; await new Promise((f) => setTimeout(f, 250)); } return true; })()" >/dev/null
expect "一路滚到最早那一条：最后一行排第 ${wan}条，是编造的最早那条（防：滚到某一段就到底了）" "$S.rows().at(-1)?.getAttribute('aria-posinset') === '$many' && $S.rows().at(-1).dataset.itemId === String(window.__fakeShell.items.at(-1).id)"
ab eval "(async () => { const sc = $sc; sc.scrollTop = sc.scrollHeight - sc.clientHeight - 900; await new Promise((f) => setTimeout(f, 300)); sc.scrollTop = sc.scrollHeight; await new Promise((f) => setTimeout(f, 300)); return true; })()" >/dev/null
check "跳过几次以后再滚到最底：停在最底，最后一行整条露出来（防：被推回去一大段、最后一条露不全，第 1 段第 41 张工单）" "(() => { const sc = $sc, last = $S.rows().at(-1); return sc.scrollHeight - sc.clientHeight - sc.scrollTop < 1 && last.getAttribute('aria-posinset') === '$many' && last.getBoundingClientRect().bottom <= sc.getBoundingClientRect().bottom + 0.5; })()"
check "最早那条的时间轴在最后一根（2019年）" "$ticks.at(-1).classList.contains('here')"
ab eval "window.__size1 = $size; true" >/dev/null
print -r -- "  内存：刚打开 $(ab eval 'JSON.stringify(window.__size0)')，滚到最早那条 $(ab eval 'JSON.stringify(window.__size1)')（heap 是网页占的内存，单位 MB，只印出来看）"
check "滚到最早那条：页面上的元素、列表的高度都和刚打开时差不多（防：滚得越远装得越多，内存跟着涨）" "window.__size1.nodes <= window.__size0.nodes * 1.5 && window.__size1.height <= window.__size0.height * 1.5"
no_page_errors "${wan}条"
# 这么多条占着不少内存：跑完就关掉这个浏览器
ab close >/dev/null 2>&1 || true
