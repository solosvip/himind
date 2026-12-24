# 网页检查：知识库接三万条（每个方向三万条、树上三千个主题，全是编的）。量的是速度，和 listScale.sh 一起由「网页规模」那一台单独跑。
# 看：打开知识树、五种列表各要多久；走进一层、走回来、左栏展开时最慢的一帧；提示词墙从头滚到底每一帧多久。
# 从点下去那一刻量到新样子画到屏幕上；假外框回话几乎不花时间，量的是网页这一边。后台那一边由「后台规模」守着。
# 打开、走一步各量三回取中间那回：机器偶尔忙一下，单次不准。每个 ✓ 后面写着它防什么问题。
# 另开一个浏览器：listScale.sh 装过十万条，收尾时把它那个关了（正关着就去叫，叫到的是快没了的那个）
session="$session-kb"
ab set viewport 1440 900 >/dev/null
count=30000

# 页面里量时间的小工具：open 点一下、等 to 画出来用了几毫秒；move 点一下、往后 ms 毫秒里最慢的一帧多久（worst）、从第几毫秒起（when）
gauge="(() => {
  const painted = () => new Promise((done) => requestAnimationFrame(() => {
    const c = new MessageChannel(); c.port1.onmessage = done; c.port2.postMessage(0);
  }));
  const q = (s) => document.querySelector(s);
  const g = window.__gauge = { opened: {}, worst: {}, when: {}, wall: null };
  const put = (into, name, value) => (into[name] ??= []).push(Math.round(value));
  g.open = async (name, from, to) => {
    const t0 = performance.now();
    q(from).click();
    while (!q(to) && performance.now() - t0 < 5000) await painted();
    await painted();
    put(g.opened, name, performance.now() - t0);
  };
  g.move = async (name, button, ms) => {
    const start = performance.now();
    let last = start, worst = 0, when = 0;
    button.click();
    while (last < start + ms) {
      await painted();
      const now = performance.now();
      if (now - last > worst) [worst, when] = [now - last, last - start];
      last = now;
    }
    put(g.worst, name, worst);
    put(g.when, name, when);
  };
  g.scroll = async () => {
    const sc = q('.kb-lib-scroll'), dts = [], start = performance.now();
    let last = start, blank = 0, still = 0;
    while (still < 30 && performance.now() - start < 45000) {
      const was = sc.scrollTop;
      sc.scrollTop += sc.clientHeight * 3;
      await painted();
      const now = performance.now(), box = sc.getBoundingClientRect();
      dts.push(now - last); last = now;
      still = sc.scrollTop === was ? still + 1 : 0;
      const seen = (r) => r.bottom > box.top && r.top < box.bottom;
      if (![...document.querySelectorAll('.kb-card')].some((c) => seen(c.getBoundingClientRect()))) blank++;
    }
    dts.sort((a, b) => a - b);
    g.wall = {
      frames: dts.length, blank, p95: Math.round(dts[Math.floor(dts.length * 0.95)]), over50: dts.filter((d) => d > 50).length, worst: Math.round(dts.at(-1)),
      height: sc.scrollHeight, cards: document.querySelectorAll('.kb-card').length, seconds: Math.round((performance.now() - start) / 1000),
    };
  };
  const middle = (all) => [...all].sort((a, b) => a - b)[Math.floor(all.length / 2)];
  g.slow = (into, limit) => Object.entries(into).filter(([, all]) => middle(all) > limit).map(([name, all]) => name + ' ' + all.join('/'));
  return true;
})()"
report() { print -r -- "  当时：$(ab eval "JSON.stringify(window.__gauge$1)")"; }
# 上一页量的先收起来，开下一页再放回去接着记
kept='{"opened":{},"worst":{},"when":{}}'
for round in 1 2 3; do
  open_shell "?sources=all&kbtree=huge&kbentries=$count"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
  steady "document.getElementsByTagName('*').length"
  ab eval "$gauge; Object.assign(window.__gauge, $kept); true" >/dev/null
  ab eval "window.__gauge.open('知识树', '.sb-nav [data-kb]', '.kt-trunk').then(() => true)" >/dev/null
  steady "document.getElementsByTagName('*').length"
  ab eval "window.__gauge.move('左栏展开', document.querySelector('.sb-tree .sb-fold'), 500).then(() => true)" >/dev/null
  ab eval "window.__gauge.move('走进主干', document.querySelector('.kt-trunk'), 1200).then(() => true)" >/dev/null
  check "走进主干了（防：点空了，量的是没动的页面）" "document.querySelectorAll('.kt-limb .kt-row').length > 3"
  ab eval "window.__gauge.move('走回整棵树', document.querySelector('.list-pane .tb button[aria-label^=返回]'), 1200).then(() => true)" >/dev/null
  check "走回来了" "!!document.querySelector('.kt-trunk') && !document.querySelector('.kt-limb')"
  for one in '1 知识点 .kb-wv' '2 提示词 .kb-card' '3 写作方法 .kb-op' '4 选题 .kb-pi' '5 工具 .kb-tool'; do
    row=(${=one})
    ab eval "window.__gauge.open('${row[2]}', '[data-kb-row=d000000000${row[1]}]', '${row[3]}').then(() => true)" >/dev/null
  done
  (( round == 3 )) || kept=$(ab eval "(({ opened, worst, when }) => ({ opened, worst, when }))(window.__gauge)")
done
report .opened
report .worst
report .when
check "三万条：打开知识树、五种列表，中间那回都不到 100 毫秒（防：点了等一下才出来）" "window.__gauge.slow(window.__gauge.opened, 100).join('；') === ''"
check "左栏展开、走进主干、走回来：中间那回最慢的一帧不超过 50 毫秒（防：动画一顿一顿）" "window.__gauge.slow(window.__gauge.worst, 50).join('；') === ''"

ab eval "document.querySelector('[data-kb-row=d0000000002]').click()" >/dev/null
expect "回到提示词墙" "document.querySelectorAll('.kb-card').length > 3"
ab eval "window.__gauge.scroll().then(() => true)" >/dev/null
report .wall
check "提示词墙一路滚到底，三万张都接上了（防：滚到一半就到头）" "window.__gauge.wall.height > 1000000"
check "一路滚下来没有露白的一帧，页面上也只画着看得见的那些（防：滚快了一片空白；几万张全留在页面上）" "window.__gauge.wall.blank === 0 && window.__gauge.wall.cards < 120"
check "提示词墙每一帧不卡：没有超过 50 毫秒的帧（防：滚着滚着顿一下）" "window.__gauge.wall.over50 === 0"
no_page_errors "知识库三万条"
ab close >/dev/null 2>&1 || true
