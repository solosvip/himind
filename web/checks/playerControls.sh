# 网页检查：视频播放器的控制栏什么时候收（待定第 26 张，2026-11-30 用户定；browserCheck.sh 拼进来跑，自己开页：lib/viewerPage.zsh，用它的 $V、play_one；开着的是一条有两个视频的）。
# 放着：鼠标一动就出来，停两秒收起，移出画面马上收；正在用（指着控制栏或音量条、拖着、菜单开着、用 Tab 走在里面）不收，停着一直在；收就收干净、不接鼠标；全屏里鼠标箭头跟着藏。
open_viewer
ab eval "$V.addTwo(); true" >/dev/null
expect "那条在列表里（检查自己的准备）" "!!$P.rowOf($V.two)"
ab eval "$P.openRow($V.two); true" >/dev/null
expect "两个视频都画出来了（检查自己的准备）" "!!$V.startButton(0) && !!$V.startButton(1) && $V.player(1).readyState >= 1"
ab eval "$(cat <<'JS'
window.__pc = (() => {
  const box = () => window.__vd.cells()[0].querySelector('.player');
  const at = (q, pseudo) => getComputedStyle(box().querySelector(q), pseudo);
  const parts = () => [at('.player-btn').opacity, at('.player-time').opacity, at('.player-slider').opacity, at('.player-more').opacity, at('.player-bar', '::before').opacity];
  // 几秒、马上，一律在页面里记时间：从外面数，CI 虚拟机慢，会把慢当成没收
  const last = {}, log = [];
  let from = 0;
  const watch = () => {
    const note = (event) => (last[event.type] = performance.now());
    // 移出去听 pointerout：收起就在控制栏自己的 pointerleave 里，听播放器的 pointerleave 要晚一步
    for (const type of ['pointermove', 'pointerdown', 'pointerup', 'pointerout', 'keydown', 'keyup']) window.addEventListener(type, note, true);
    const controls = box().querySelector('.player-controls');
    new MutationObserver(() => log.push({ shown: controls.hasAttribute('data-visible'), at: performance.now(), last: { ...last } })).observe(controls, { attributeFilter: ['data-visible'] });
    return true;
  };
  // 最近一回收起，离那之前最后一次（鼠标动、松手、移出去……）多少毫秒；现在看得见就是 -1
  const hid = (type) => { const one = log.at(-1); return one && !one.shown ? Math.round(one.at - one.last[type]) : -1; };
  // 最近一回出来，离那之前最后一次按键多少毫秒
  const came = (type) => { const one = log.findLast((x) => x.shown); return one ? Math.round(one.at - one.last[type]) : -1; };
  return {
    box, watch, hid, came, log,
    // 从这里数起，收过几回（中间闪一下也算一回）
    mark: () => (from = log.length) >= 0,
    hides: () => log.slice(from).filter((one) => !one.shown).length,
    // 马上收：1 秒以内。要分清的是「马上」和「数两秒」（1.8 秒起）、「从此不收」；原来卡在 0.5 秒，CI 挤时收得晚了 13 毫秒也算没过（待定第 109 张，#390）
    soon: (type) => hid(type) >= 0 && hid(type) < 1000,
    two: (type) => hid(type) > 1800 && hid(type) < 4000,
    visible: () => box().querySelector('.player-controls')?.hasAttribute('data-visible') ?? false,
    all: (v) => parts().every((one) => one === v),
    pop: () => at('.player-volume-box').opacity,
    takes: () => at('.player-bar').pointerEvents,
    q: (q) => box().querySelector(q),
    // 画面外、不在按钮和链接上的一点（"x y"），从下往上找
    away: () => {
      for (let y = innerHeight - 20; y > 0; y -= 20) {
        const on = document.elementFromPoint(1200, y);
        if (on && !on.closest('button, a, input, [role]:not([role=region], [role=article]), .player')) return `1200 ${y}`;
      }
      return '1200 8';
    },
    // 画面上没被菜单、控制栏盖着的一点（"x y"，找不到是空的）：菜单开着时鼠标停上去，不会落在哪一项上。
    // 待定第 109 张：原来停在画面正中，正好是「下载视频」那一项，CI 机器挤时停过 0.2 秒，它的下一级打开了，Esc 只收那一级
    bare: () => {
      const r = box().getBoundingClientRect();
      for (const fx of [0.2, 0.5, 0.8]) for (const fy of [0.3, 0.5, 0.7]) {
        const x = Math.round(r.left + r.width * fx), y = Math.round(r.top + r.height * fy), under = document.elementFromPoint(x, y);
        if (under && box().contains(under) && !under.closest('.menu, .player-bar')) return `${x} ${y}`;
      }
      return '';
    },
    // 画面外一处手形箭头（字按钮、链接）的正中（"x y"，找不到是空的）：落到手形箭头上，Chrome 会在控制栏收起之前先单独算一回样式（待定第 145 张）
    hand: () => {
      for (const one of document.querySelectorAll('button, a')) {
        const r = one.getBoundingClientRect(), x = Math.round(r.left + r.width / 2), y = Math.round(r.top + r.height / 2);
        if (!r.width || x <= 0 || x >= innerWidth || y <= 0 || y >= innerHeight || one.closest('.player')) continue;
        if (getComputedStyle(one).cursor === 'pointer' && document.elementFromPoint(x, y)?.closest('button, a') === one) return `${x} ${y}`;
      }
      return '';
    },
    // 从喇叭上移出去以后逐帧记 3 秒：玻璃、按钮、音量条各淡到几成，音量条离控制栏顶多远
    fade: () => {
      const frames = (window.__pcFade = []), begin = performance.now(), end = begin + 3000;
      const top = (q) => box().querySelector(q).getBoundingClientRect().top;
      const sinking = () => box().querySelector('.player-volume-box').getAnimations().some((one) => one.transitionProperty === 'translate');
      const step = () => {
        const parts = [+at('.player-bar', '::before').opacity, +at('.player-btn').opacity, +at('.player-volume-box').opacity];
        frames.push({ t: performance.now() - begin, parts, y: top('.player-volume-box') - top('.player-bar'), sinking: sinking() });
        if (performance.now() < end) requestAnimationFrame(step);
      };
      step();
      return true;
    },
    // 淡到几成每一帧都一样，最后都是 0。没过时印出头一帧对不上的前后几帧（待定第 173 张：CI 里偶发没过只印了 false，看不出谁先淡、差几帧）：
    // 每帧写开始记以后第几毫秒、玻璃、按钮、音量条各淡到几成
    together: () => {
      const f = window.__pcFade;
      const apart = ({ parts }) => Math.max(...parts) - Math.min(...parts) >= 0.02;
      if (f.length > 5 && f.at(-1).parts.every((one) => one === 0) && !f.some(apart)) return true;
      const first = Math.max(0, f.findIndex(apart));
      const frame = ({ t, parts }) => [Math.round(t), ...parts.map((one) => +one.toFixed(3))];
      return JSON.stringify({ frames: f.length, last: frame(f.at(-1)), from: first, around: f.slice(Math.max(0, first - 2), first + 6).map(frame) });
    },
    // 玻璃还没开始淡的那几帧（收起的头一帧也在里面），音量条没先往下跳：挪了不到收起时一共要沉的一半。
    // 要拦的是一帧就沉到底、再淡。机器忙时沉会比淡早一两帧起步、每帧挪不到 1 像素，眼睛看不出，不拦：
    // 原来要求一点不挪，CI 里偶发没过；沉和淡挪到同一个元素上（v0.4.565）也一样早一两帧（待定第 164 张）。
    // GitHub 的机器挤时一帧要 50 毫秒，早那两帧就沉过了一半；画得快的那台一帧才 10 毫秒，早了三帧，一共 60 毫秒（都是 2026-12-23）。
    // 所以挪过一半的，要正照过渡往下走、早的不超过两帧或者十分之一秒才放过；一下跳到底的没有过渡，拦得和原来一样。
    // 没过时印出这几帧和紧接着的三帧：开始记以后第几毫秒，玻璃、按钮、音量条各淡到几成，音量条离控制栏顶多远、在不在过渡，一共沉了多少
    still: () => {
      const f = window.__pcFade, held = f.filter(({ parts }) => parts[0] === 1), sink = f.at(-1).y - f[0].y;
      const gone = held.map(({ t, y, sinking }) => ({ t, far: Math.abs(y - f[0].y), sinking })).filter(({ far }) => far >= 0.5);
      const early = () => (f[held.length]?.t ?? Infinity) - gone[0].t;
      if (gone.every(({ far }) => far < Math.max(0.5, sink / 2)) || (gone.every((one) => one.sinking) && (gone.length <= 2 || early() <= 100))) return true;
      const frame = ({ t, parts, y, sinking }) => ({ t: Math.round(t), parts: parts.map((one) => +one.toFixed(3)), y: +y.toFixed(1), sinking });
      return JSON.stringify({ sink: +sink.toFixed(1), held: held.length, frames: f.slice(0, held.length + 3).map(frame) });
    },
    // 没过时印的现场（待定第 109 张：CI 机器忙时这几条偶发没过，只印 false 看不出原因）：
    // 菜单还剩几层、看得见没有、离那一下（type）多久收的、多久出来的、最近三回出来收起的时刻
    scene: (type) => JSON.stringify({ menus: window.__vd.levels().length, shown: box().querySelector('.player-controls')?.hasAttribute('data-visible'),
      hid: hid(type), came: came(type), log: log.slice(-3).map((one) => [one.shown, Math.round(one.at)]) }),
  };
})();
true
JS
)" >/dev/null
C="window.__pc"
pc_at() { local at=$(ab eval "$V.xy($1)" | tail -1 | tr -d '"'); ab mouse move ${=at} >/dev/null }
pc_click() { pc_at "$1"; ab mouse down >/dev/null; ab mouse up >/dev/null }
# 移出画面，落在详情里的空白处。原来固定落在 (1200, 880)，详情多了一行以后那里正好是「打开设置」，音量条晚一帧淡（待定第 145 张，已修，下面「一起淡」专门落一回）
pc_away() { local at=$(ab eval "$C.away()" | tail -1 | tr -d '"'); ab mouse move ${=at} >/dev/null }
pc_bare() { local at=$(ab eval "$C.bare()" | tail -1 | tr -d '"'); ab mouse move ${=at} >/dev/null }
pc_hand() { local at=$(ab eval "$C.hand()" | tail -1 | tr -d '"'); ab mouse move ${=at} >/dev/null }
play_one 0
expect "放起来了（检查自己的准备）" "!$V.player(0).paused && $C.visible()"
check "盯着控制栏什么时候收（检查自己的准备）" "$C.watch()"

if section 1 什么时候收; then
pc_at "$C.box()"
expect "放着，鼠标停在画面上两秒：收起来，按钮、进度、时间、垫底的玻璃一块不剩（防：按钮没了，深色的玻璃条还留在画面上）" "!$C.visible() && $C.all('0')"
check "收了就不接鼠标：点那块等于点画面（防：误碰看不见的按钮）" "$C.takes() === 'none'"
pc_at "$C.q('.player-volume .player-btn')"
expect "鼠标一动就出来（防：要点一下才出）" "$C.visible() && $C.all('1') && $C.takes() === 'auto'"
check "按钮悬停、按下照样有过渡，淡出没有把它们顶掉（防：一下亮一下暗，生硬）" "['background-color', 'scale', 'opacity'].every((one) => getComputedStyle($C.q('.player-btn')).transitionProperty.split(', ').includes(one))"
sleep 2.8
check "停在喇叭上：控制栏、音量条都不收（防：正要调音量，在手底下没了）" "$C.visible() && $C.all('1') && $C.pop() === '1'"
pc_at "$C.q('.player-volume-slider')"; sleep 2.8
check "停在浮出来的音量条上：不收（防：同上）" "$C.visible() && $C.pop() === '1'"
pc_at "$C.q('.player-slider')"; sleep 2.8
check "停在进度条上：不收，音量条收走（防：看着是几分几秒，在手底下没了）" "$C.visible() && $C.all('1') && $C.pop() === '0'"
ab eval "$C.mark()" >/dev/null; pc_at "$C.box()"
expect "从控制栏移到画面上：重新数两秒再收（防：一移开就没，来不及移回去；从此不收）" \
  "!$C.visible() && $C.all('0') && $C.two('pointermove') && $C.hides() === 1 || $C.scene('pointermove')"
pc_at "$C.q('.player-bar')"; expect "出来了（检查自己的准备）" "$C.visible()"
pc_away
expect "从控制栏上直接移出画面：马上收（防：人走了它还占着画面）" "$C.soon('pointerout') || $C.scene('pointerout')"
no_page_errors "视频播放器的控制栏：什么时候收"
fi

if section 2 淡出、拖进度; then
# 一起淡：从喇叭上移出画面，逐帧记下玻璃、按钮、音量条各淡到几成，音量条离控制栏顶多远
pc_fade() { pc_at "$C.q('.player-volume .player-btn')"; expect "音量条出来了（检查自己的准备）" "$C.pop() === '1'"; ab eval "$C.fade()" >/dev/null }
pc_fade; pc_away
expect "从喇叭上移出画面：玻璃、按钮、音量条淡到几成每一帧都一样（防：音量条慢半拍，单独挂在画面上）" "$C.together()"
check "还没开始淡的那几帧，音量条没先往下跳：挪了不到要沉的一半（防：先往下跳一截再淡）" "$C.still()"
check "画面外有一处手形箭头的字按钮或链接（检查自己的准备）" "$C.hand() !== ''"
pc_fade; pc_hand
expect "从喇叭上移到画面外的字按钮上：照样每一帧都一样（防：Chrome 落到手形箭头上会先单独算一回样式，音量条晚 90 毫秒才淡）" "$C.together()"
check "落到字按钮上：还没开始淡的那几帧，音量条也没先往下跳（防：同上）" "$C.still()"
pc_at "$C.q('.player-slider')"; ab mouse down >/dev/null; pc_at "$C.q('.player-poster, .player-video')"; sleep 2.8
check "按着拖进度拖到画面上：没松手就不收（防：拖到一半没了）" "$C.visible() && $C.all('1')"
pc_away; ab mouse up >/dev/null
expect "在画面外松手：马上收（防：松手以后还要等）" "$C.soon('pointerup') || $C.scene('pointerup')"
no_page_errors "视频播放器的控制栏：淡出、拖进度"
fi

if section 3 菜单、键盘; then
# 菜单
pc_at "$C.box()"; pc_click "$C.q('.player-more')"
expect "「⋯」点开了（检查自己的准备）" "$V.levels().length === 1"
pc_away; sleep 2.8
check "菜单开着、鼠标移到画面外：控制栏不收，还点得中（防：看得见点不中，点下去穿到画面上变成暂停）" "$C.visible() && $C.all('1') && $C.takes() === 'auto'"
ab mouse down >/dev/null; ab mouse up >/dev/null
expect "点画面外关掉菜单：马上收（防：焦点落回「⋯」被当成又在用）" "$V.levels().length === 0 && $C.soon('pointerdown') || $C.scene('pointerdown')"
pc_at "$C.box()"; pc_click "$C.q('.player-more')"
expect "「⋯」又点开了（检查自己的准备）" "$V.levels().length === 1"
check "画面上有一块没被菜单盖着（检查自己的准备：鼠标停到菜单的哪一项上，过 0.2 秒会打开它的下一级，Esc 就只收那一级）" "$C.bare() !== ''"
pc_bare; ab press Escape >/dev/null
expect "按 Esc 关掉菜单：数两秒收起（防：焦点落回「⋯」，从此不收）" "$V.levels().length === 0 && $C.two('keyup') || $C.scene('keyup')"
# 键盘
ab eval "$C.box().focus(); true" >/dev/null
expect "拿到焦点露一下就收（检查自己的准备：不等它收，按 → 出没出来就看不出）" "document.activeElement === $C.box() && $C.log.at(-1).last.keydown < $C.log.findLast((x) => x.shown).at && !$C.visible() && $C.all('0')"
ab press ArrowRight >/dev/null
expect "按 →：马上出来，两秒后收（防：键盘操作了不知道到哪了；从此不收）" \
  "!$C.visible() && $C.all('0') && $C.came('keydown') >= 0 && $C.came('keydown') < 500 && $C.two('keyup') || $C.scene('keyup')"
ab eval "$C.box().focus(); true" >/dev/null; ab press Tab >/dev/null; sleep 2.8
check "用 Tab 走进控制栏：一直在（防：走到一半没了，不知道焦点在哪）" "$C.visible() && $C.all('1') && $C.q('.player-bar').contains(document.activeElement)"
ab eval "document.activeElement.blur(); true" >/dev/null
expect "走出来：数两秒收起（防：从此不收）" "!$C.visible() && $C.all('0')"
no_page_errors "视频播放器的控制栏：菜单、键盘"
fi

if section 4 停着、全屏; then
# 停着
pc_at "$C.box()"; ab eval "$V.player(0).pause(); true" >/dev/null; pc_away; sleep 2.8
check "停着、鼠标在画面外：一直在（防：要晃一下鼠标才看得到进度、接着放）" "$C.visible() && $C.all('1') && $C.takes() === 'auto'"
# 全屏：鼠标箭头
ab eval "$V.player(0).play(); true" >/dev/null
pc_click "$C.q('.player-bar > button:last-child')"
expect "全屏了（检查自己的准备）" "document.fullscreenElement === $C.box()"
pc_at "$C.box()"
check "全屏里鼠标一动：箭头在（防：藏了不回来）" "getComputedStyle($C.box()).cursor !== 'none'"
expect "全屏里停两秒：控制栏收起，鼠标箭头跟着藏，画面上、控制栏那块都藏（防：箭头一直挡着画面）" "!$C.visible() && $C.all('0') && [$C.box(), $C.q('.player-btn')].every((one) => { const r = one.getBoundingClientRect(); return getComputedStyle(document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)).cursor === 'none'; })"
ab mouse move 300 300 >/dev/null
expect "再动一下：箭头和控制栏一起回来" "$C.visible() && getComputedStyle($C.box()).cursor !== 'none'"
ab eval "document.exitFullscreen?.().catch(() => {}); true" >/dev/null
expect "退出全屏（检查自己的准备）" "!document.fullscreenElement && $V.cells().length === 2"
pc_at "$C.box()"
expect "窗口里收起时箭头不藏（防：要去点别处时找不到箭头）" "!$C.visible() && getComputedStyle($C.box()).cursor !== 'none'"
ab eval "document.querySelectorAll('video.player-video').forEach((one) => one.pause()); true" >/dev/null
pc_away
no_page_errors "视频播放器的控制栏：停着、全屏"
fi
