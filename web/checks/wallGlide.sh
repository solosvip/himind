# 网页检查：该滑过去的真的滑了（待定第 244 张；browserCheck.sh 拼进来跑，自己开页）：卡片墙变宽变窄、知识库每段的名字、图文翻一张。
# 以前读错了时长（读出来是 0），全都一下子跳过去，谁也没发现。不看快慢：在起滑那一刻把它停在开头，量是不是从原来的位置出发、
# 走多久、起了几次——机器再慢也一样。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__gl = (() => {
  // 在自己那一栏里的位置：收侧栏时整栏也在挪，那不算
  const box = (el) => {
    const r = el.getBoundingClientRect(), pane = el.closest('.list-pane')?.getBoundingClientRect().left ?? 0;
    return [r.left - pane, r.top, r.width].map((n) => Math.round(n * 10) / 10);
  };
  const find = (what) => [...document.querySelectorAll(what)];
  const real = Element.prototype.animate;
  let was = new Map(), made = [];
  // 记下这些眼下在哪；之后谁起滑，就停在开头量一眼，再接着走
  const watch = (what) => {
    was = new Map(find(what).map((el) => [el, box(el)]));
    made = [];
    Element.prototype.animate = function (frames, how) {
      const run = real.call(this, frames, how);
      if (!this.matches(what)) return run;
      run.pause();
      run.currentTime = 0;
      made.push({ el: this, at: box(this), ms: how.duration, along: moving('.win > .sb') });
      run.play();
      return run;
    };
  };
  const moving = (what) => find(what).some((el) => el.getAnimations().some((one) => one.playState === 'running' && one.transitionProperty === 'margin-left'));
  const inView = (b) => b[1] < innerHeight && b[1] > -200;
  // 原来看得见、起了滑的：几个、离原来的位置最多差多少、各起了几次、走多久
  const told = () => {
    const seen = made.filter((one) => was.has(one.el) && inView(was.get(one.el)));
    const off = seen.map((one) => Math.max(...one.at.map((n, i) => Math.abs(n - was.get(one.el)[i]))));
    const times = Math.max(0, ...seen.map((one) => seen.filter((two) => two.el === one.el).length));
    return { n: seen.length, off: Math.max(0, ...off), times, ms: [...new Set(made.map((one) => one.ms))].join() };
  };
  // 都从原来的位置出发、各起一次、走一个版面动作那么久
  const slid = (least) => {
    const now = told();
    return (now.n >= least && now.off < 1 && now.times === 1 && now.ms === String(layout())) || JSON.stringify(now);
  };
  // 侧栏还在滑的时候卡片就跟着起滑了
  const together = () => made.length > 0 && made.every((one) => one.along);
  const layout = () => parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--t-layout'));
  const card = (nth) => find('.list-pane [data-card-key]').find((el) => el.getAttribute('aria-posinset') === String(nth));
  const whole = (el) => { const b = el.getBoundingClientRect(); return (b.top >= 70 && b.bottom <= innerHeight) || JSON.stringify(box(el)); };
  // 跟着滚动走的（详情底条两头的淡边）没有停不停这回事，不算
  const still = () => document.getAnimations().every((one) =>
    one.playState !== 'running' || one.timeline !== document.timeline || one.effect.getTiming().iterations === Infinity);
  return { find, watch, told, slid, together, card, whole, still, made: () => made };
})();
JS
)" >/dev/null
G=window.__gl

cards=".list-pane [data-card-key]"
# 点 $1 这颗按钮之前先记下 $2 这些东西在哪
press() { ab eval "$G.watch('$2'), document.querySelector('$1').click()" >/dev/null; }
close='.detail-body [aria-label=\"关闭\"]' hide='[aria-label=\"隐藏侧栏\"]' show='[aria-label=\"显示侧栏\"]'

ab eval "document.querySelector('.sb-nav [data-source=\"xhs\"]').click()" >/dev/null
expect "到小红书，开着第一张（检查自己的准备）" "$S.detail() === 'split' && $G.card(6) && $G.still()"
press "$close" "$cards"
expect "关上详情、列数变多：眼前每一张都从原来的位置滑过去，一次到位（防：一下子跳过去；来回重排、滑滑停停）" "$S.detail() === 'none' && $G.still() && $G.slid(2)"
ab eval "$G.watch('$cards'), $G.card(6).click()" >/dev/null
expect "点第二排的一张、列数变少：也是从原来的位置滑过去" "$S.detail() === 'split' && $G.still() && $G.slid(6)"
check "点的那一张滑完整张看得见（防：掉到窗口下面去）" "$G.whole($G.card(6))"
press "$close" "$cards"
expect "关上详情（检查自己的准备）" "$S.detail() === 'none' && $G.still() && !!$G.card(6)"
press "$hide" "$cards"
expect "收起侧栏：卡片和侧栏一起滑，一次到位（防：侧栏滑完、停一下，卡片才动）" "$G.still() && $G.together() && $G.slid(6)"
press "$show" "$cards"
expect "展开侧栏也一样" "$G.still() && $G.together() && $G.slid(6)"

# 窗口窄一点：开着详情时放不下侧栏，关上详情时列表和侧栏一起变
ab set viewport 1180 900 >/dev/null
ab eval "$G.card(1).click()" >/dev/null
expect "窄一点的窗口里开着详情，侧栏收着（检查自己的准备）" "$S.detail() === 'split' && document.querySelector('.win').dataset.sidebar === 'closed' && $G.still()"
press "$close" "$cards"
expect "关上详情，侧栏同时展开：卡片照样一次滑到位（防：两样一起变时每一帧重排一回）" \
  "document.querySelector('.win').dataset.sidebar === 'open' && $G.still() && $G.slid(1)"
ab set viewport 1440 900 >/dev/null

# 图文翻一张
ab eval "window.__four = window.__fakeShell.items.find((one) => one.source === 'xhs' && !one.trashed && one.note?.count === 4).id" >/dev/null
expect "窗口变回来，那一张四图的在墙上（检查自己的准备）" "$G.still() && !!document.querySelector('${cards}[data-card-key=\"' + window.__four + '\"]')"
ab eval "document.querySelector('${cards}[data-card-key=\"' + window.__four + '\"]').click()" >/dev/null
expect "开着四张图的一条（检查自己的准备）" "document.querySelector('.detail-body:not(.detail-ghost) .note-count')?.textContent === '1/4' && $G.still()"
ab eval "$G.watch('.note-track'), document.querySelector('.detail-body:not(.detail-ghost) .note-nav[data-side=right]').click()" >/dev/null
expect "图文翻一张：从这一张滑到下一张（防：一下子换过去）" \
  "document.querySelector('.detail-body:not(.detail-ghost) .note-count').textContent === '2/4' && $G.still() && $G.slid(1)"

# 知识库的提示词：每段左边的名字跟着自己那一段走
heads=".card-wall-rail > *"
ab eval "document.querySelector('.sb-nav [data-kb]').click()" >/dev/null
ab wait --fn "!!document.querySelector('[data-kb-row=d0000000002]')" >/dev/null 2>&1 || true
ab eval "document.querySelector('[data-kb-row=d0000000002]').click()" >/dev/null
expect "到知识库的提示词，分了几段（检查自己的准备）" "$G.find('$heads').length > 2 && $G.still()"
ab eval "document.querySelector('.kb-lib-scroll').scrollTop = 700" >/dev/null
expect "滚下去一截（检查自己的准备）" "document.querySelector('.kb-lib-scroll').scrollTop > 600 && $G.still()"
press "$hide" "$heads, $cards"
expect "知识库里收起侧栏：卡片、每段的名字都从原来的位置滑过去（防：卡片在滑、名字一下跳走）" \
  "$G.still() && $G.slid(3) && $G.made().some((one) => one.el.matches('$heads'))"

# 减少动态效果：直接到位
ab set media light reduced-motion >/dev/null
press "$show" "$heads, $cards"
expect "减少动态效果时直接到位，不滑" "document.querySelector('.win').dataset.sidebar === 'open' && $G.still() && $G.made().length === 0"
ab set media light no-preference >/dev/null
no_page_errors "该滑的滑"
