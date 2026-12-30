# 网页检查：知识库接三万条（每个方向三万条、树上三千个主题，全是编的）。量的是速度，和 listScale.sh 一起由「网页规模」那一台单独跑。
# 看：打开知识树、五种列表各要多久；走进一层、走回来、左栏展开时最慢的一帧；提示词墙从头滚到底每一帧多久。
# 从点下去那一刻量到新样子画到屏幕上；假外框回话几乎不花时间，量的是网页这一边。后台那一边由「后台规模」守着。
# 打开、走一步各量三回取中间那回：机器偶尔忙一下，单次不准。每个 ✓ 后面写着它防什么问题。
# 跑检查的机器有快有慢（同一种里能差将近一倍），上限照尺子折算：尺子是一段固定的活，和这几页画的东西一个样（一批带字的行排一遍版、画布上画几千根线），
# 不用应用的代码，机器慢它和页面一起慢，代码慢了它不跟着变。机器比平时慢几倍上限放几倍，最多两倍（后台那几条量速度的检查同一个办法）
# 另开一个浏览器：listScale.sh 装过十万条，收尾时把它那个关了（正关着就去叫，叫到的是快没了的那个）
session="$session-kb"
ab set viewport 1440 900 >/dev/null
count=30000
ruler_usual=60 # 尺子在快的那种检查机上量一回几毫秒（2026-12-24 量了六台：56～115，走动、打开的时间跟着它成比例）

# 页面里量时间的小工具：open 点一下、等 to 画出来用了几毫秒；move 点一下、往后 ms 毫秒里最慢的一帧多久（worst）、从第几毫秒起（when）
gauge="(() => {
  const USUAL = $ruler_usual;
  // 十秒一帧都没画就报出来，说清页面看不看得见：光等的话这一句三十秒才被掐断，看不出是页面卡死了，还是浏览器不画了（待定 248）
  let frames = 0;
  const painted = () => new Promise((done, fail) => {
    const late = setTimeout(() => fail(new Error('十秒没画一帧：页面 ' + document.visibilityState + '，这之前画了 ' + frames + ' 帧')), 10000);
    requestAnimationFrame(() => {
      const c = new MessageChannel();
      c.port1.onmessage = () => { clearTimeout(late); frames++; done(); };
      c.port2.postMessage(0);
    });
  });
  const q = (s) => document.querySelector(s);
  const g = window.__gauge = { opened: {}, worst: {}, when: {}, rules: {}, walls: {}, end: null };
  const put = (into, name, value) => (into[name] ??= []).push(Math.round(value));
  g.open = async (name, from, to) => {
    const t0 = performance.now();
    q(from).click();
    while (!q(to) && performance.now() - t0 < 5000) await painted();
    await painted();
    put(g.opened, name, performance.now() - t0);
  };
  g.ruler = () => {
    const once = () => {
      const t0 = performance.now();
      const box = document.body.appendChild(document.createElement('div'));
      box.style.cssText = 'position:fixed;top:0;left:0;width:720px;visibility:hidden';
      box.innerHTML = Array.from({ length: 2000 }, (_, i) => '<p><b>一段固定的字 ' + i + '</b> <span>另一段 ' + (i % 97) + '</span></p>').join('');
      box.getBoundingClientRect();
      const canvas = document.createElement('canvas');
      canvas.width = 1600; canvas.height = 1000;
      const pen = canvas.getContext('2d');
      for (let i = 0; i < 4000; i++) {
        pen.beginPath(); pen.moveTo(i % 1600, 0); pen.bezierCurveTo(800, 300, 400, 700, (i * 7) % 1600, 1000); pen.stroke();
      }
      pen.getImageData(0, 0, 1, 1);
      box.remove();
      return performance.now() - t0;
    };
    put(g.rules, 'ms', [once(), once(), once(), once(), once()].sort((a, b) => a - b)[2]);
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
  // 提示词墙从 from（占全长几成）处往下甩 4 秒：每帧滚 1000 像素，和列表那份同一个快法（比触控板最快的一甩还快）。露白是眼前上下两截有一截一张卡都没有
  g.fling = async (name, from) => {
    const sc = q('.kb-lib-scroll');
    sc.scrollTop = sc.scrollHeight * from;
    for (let i = 0; i < 30; i++) await painted();
    const dts = [], start = performance.now();
    let last = start, blank = 0;
    while (performance.now() - start < 4000) {
      sc.scrollTop += 1000;
      await painted();
      const now = performance.now(), box = sc.getBoundingClientRect(), cards = [...document.querySelectorAll('.kb-card')].map((c) => c.getBoundingClientRect());
      dts.push(now - last); last = now;
      const bare = (a, b) => !cards.some((r) => r.bottom > box.top + box.height * a && r.top < box.top + box.height * b);
      if (bare(0.1, 0.3) || bare(0.6, 0.8)) blank++;
    }
    dts.sort((a, b) => a - b);
    g.walls[name] = {
      frames: dts.length, blank, p95: Math.round(dts[Math.floor(dts.length * 0.95)]),
      slow: dts.filter((d) => d > g.allowed(50)).length, worst: Math.round(dts.at(-1)),
    };
  };
  // 一路跳到最底，接到高度连着半秒不再长为止（一次接一段）：最后一张摆在墙的最下面，才算三万张都接上了
  g.toEnd = async () => {
    const sc = q('.kb-lib-scroll'), start = performance.now();
    for (let still = 0, was = -1; still < 30 && performance.now() - start < 60000; was = sc.scrollHeight) {
      sc.scrollTop = sc.scrollHeight;
      await painted();
      still = sc.scrollHeight === was ? still + 1 : 0;
    }
    const box = q('.kb-lib-scroll .card-wall-box'), cards = [...document.querySelectorAll('.kb-card')];
    const last = Math.max(0, ...cards.map((c) => c.offsetTop + c.offsetHeight));
    g.end = { height: sc.scrollHeight, left: box.offsetHeight - last, gap: Math.round(sc.scrollHeight - sc.clientHeight - sc.scrollTop), cards: cards.length };
  };
  const middle = (all) => [...all].sort((a, b) => a - b)[Math.floor(all.length / 2)];
  g.times = () => Math.min(2, Math.max(1, middle(g.rules.ms) / USUAL));
  g.allowed = (limit) => Math.round(limit * g.times());
  g.slow = (into, limit) => Object.entries(into).filter(([, all]) => middle(all) > g.allowed(limit)).map(([name, all]) => name + ' ' + all.join('/'));
  return true;
})()"
report() { print -r -- "  当时：$(ab eval "JSON.stringify(window.__gauge$1)")"; }
# 上一页量的先收起来，开下一页再放回去接着记
kept='{"opened":{},"worst":{},"when":{},"rules":{}}'
into_tree() {
  open_shell "?sources=all&kbtree=huge&kbentries=$count&kbown"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
  steady "document.getElementsByTagName('*').length"
  ab eval "$gauge; Object.assign(window.__gauge, $kept); window.__gauge.ruler(); true" >/dev/null
  ab eval "window.__gauge.open('知识树', '.sb-nav [data-kb]', '.kt-trunk').then(() => true)" >/dev/null
  steady "document.getElementsByTagName('*').length"
}
for round in 1 2 3; do
  into_tree
  ab eval "window.__gauge.move('左栏展开', document.querySelector('.sb-tree .sb-fold'), 500).then(() => true)" >/dev/null
  ab eval "window.__gauge.move('走进主干', document.querySelector('.kt-trunk'), 1200).then(() => true)" >/dev/null
  check "走进主干了（防：点空了，量的是没动的页面）" "document.querySelectorAll('.kt-limb .kt-row').length > 3"
  ab eval "window.__gauge.move('走回整棵树', document.querySelector('.list-pane .tb button[aria-label^=返回]'), 1200).then(() => true)" >/dev/null
  check "走回来了" "!!document.querySelector('.kt-trunk') && !document.querySelector('.kt-limb')"
  for one in '6 小窍门 .kb-wv' '2 提示词 .kb-card' '3 写作方法 .kb-op' '4 选题 .kb-pi' '5 工具 .kb-tool'; do
    row=(${=one})
    ab eval "window.__gauge.open('${row[2]}', '[data-kb-row=d000000000${row[1]}]', '${row[3]}').then(() => true)" >/dev/null
  done
  (( round == 3 )) || kept=$(ab eval "(({ opened, worst, when, rules }) => ({ opened, worst, when, rules }))(window.__gauge)")
done
report .opened
report .worst
report .when
report .rules
check "三万条：打开知识树、五种列表，中间那回都不到 100 毫秒（防：点了等一下才出来）" "window.__gauge.slow(window.__gauge.opened, 100).join('；') === ''"
check "左栏展开、走进主干、走回来：中间那回最慢的一帧不超过 50 毫秒（防：动画一顿一顿）" "window.__gauge.slow(window.__gauge.worst, 50).join('；') === ''"

# 后台浏览器偶尔自己锁死（Chrome 159，2026-12-30 在 GitHub 上反复甩，五百多遍里六回）：页面那个进程的线程全在等锁，处理器一点不用，叫停代码也不应。
# 不是墙的事，himind 的窗口也不用这个浏览器：换个新的再甩一回。页面自己转死的，处理器一直占着，照旧算没过（待定 248）
used() { awk '{ sum += $14 + $15 } END { print sum + 0 }' /proc/${^$(pgrep -f -- --type=renderer)}/stat; } # 几个页面进程一共用了多少处理器，一格 10 毫秒
locked() {
  [[ -r /proc/self/stat && $1 == *'CDP command timed out'* ]] || return 1
  local before=$(used)
  sleep 2
  (( $(used) - before < 10 ))
}
fling_both() {
  local one said
  ab eval "document.querySelector('[data-kb-row=d0000000002]').click()" >/dev/null || return 1
  expect "回到提示词墙" "document.querySelectorAll('.kb-card').length > 3" || return 1
  for one in "'从头', 0" "'从半当中', 0.5"; do
    said=$(ab eval "window.__gauge.fling($one).then(() => true)" 2>&1) && continue
    if locked "$said"; then return 9; fi
    print -r -- "✗ 提示词墙往下甩（$one）没甩完：$said"
    return 1
  done
}
fling_both || {
  (( $? == 9 )) || exit 1
  print -r -- "  （后台浏览器自己锁死了，不算，换个新的再甩一回）"
  session="$session-again"
  ab set viewport 1440 900 >/dev/null
  into_tree
  fling_both || exit 1
}
report .walls
check "提示词墙甩着滚，一帧都没露白（防：滚快了一片空白，等一下才画出来）" "Object.values(window.__gauge.walls).every((w) => w.blank === 0)"
# 一趟两百来帧里容两帧：浏览器回收内存那一下偶尔顿一帧，和代码快慢无关（六台机器量过，十二趟里出过一回）
check "提示词墙甩着滚不卡：超过 50 毫秒的帧一趟不过两帧（防：滚着滚着顿一下）" "Object.values(window.__gauge.walls).every((w) => w.slow <= 2)"
# 三万张要接一百多段：一句话里一直等会超过驱动给一句话的时限，开了头就回来，隔一会儿问一次
ab eval "window.__gauge.toEnd(); true" >/dev/null
deadline=$((SECONDS + 75))
until [[ $(ab eval "!!window.__gauge.end" 2>/dev/null) == true ]] || (( SECONDS >= deadline )); do sleep 1; done
report .end
check "提示词墙一路接到底，三万张都在，页面上只画着看得见的那些（防：滚到一半就到头；几万张全留在页面上）" \
  "(({ height, left, gap, cards }) => height > 1000000 && left < 100 && gap < 2 && cards < 120)(window.__gauge.end)"
no_page_errors "知识库三万条"
ab close >/dev/null 2>&1 || true
