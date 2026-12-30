# 网页检查：视频和文件页（抖音、哔哩哔哩、YouTube、本机视频、PDF、MD，第 1 段第 33 张工单；browserCheck.sh 拼进来跑，接在 notes.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S）。
# 用的是新原型的编造数据，假外框加 ?sources=all 才收着（docs/adr/0007）。
# 新原型的几条改写过来：视频浮在顶上（往下滚时播放区停在工具栏下面、滚多少缩多少、最矮半个窗口、按比例居中、两边是纸、钻进去的字看不见点不到、
# 作者那一行钻到它底下工具栏就写作者）、播放区角上的胶囊（左下、右下同一种、离边 12）、视频详情信息行（头像和第一段同一行、按段折行、不伸出去）、
# PDF一页一页（每页和标题一样宽、白纸带阴影、外面就是纸、工具栏贴着页的两边）、MD写法（属性区、行内写法、链接、双链、表格、待办、图片、提示框、目录）、
# 拖文件进窗口（蒙层、按类型归位、收不了的说一声、页面里自己拖的不算）、详情工具栏不写文件名。
# 还有：视频网格（一排排对齐、列宽在范围里、抖音竖着）、文件一行（角标、文件名、摘要、大小页数）、按文件名排、文字稿点一句跳过去。
# 等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__md = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const wait = (ms) => new Promise((done) => setTimeout(done, ms));
  // 等页面跟上刚才那一下滚动：播放区连着 3 帧位置、大小都不变才量，最多等 2 秒。只固定等一下不够：
  // CI 里几路同时跑、机器满时，滚动事件、重画会晚过它，量到的还是上一下的（2026-12-02 #280：滚 150 时还是没缩的高）
  const settle = async () => {
    // 只认真画过的帧：机器很挤时 0.1 秒里一帧都没画，量到的还是老样子，不算停稳（待定第 205 张）
    const frame = () => Promise.race([new Promise((done) => requestAnimationFrame(() => done(true))), wait(100)]);
    let last = '', same = 0;
    for (let n = 0; n < 120 && same < 3; n++) {
      const drawn = await frame();
      const r = d('.vd-player').getBoundingClientRect(), now = [r.left, r.top, r.width, r.height].join();
      same = drawn && now === last ? same + 1 : 0;
      last = now;
    }
  };
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const dd = (sel) => $$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const page = () => $('.detail-pane .detail-body:not(.detail-ghost) > .scroller');
  const cards = () => $$('.list-pane .video-card');
  const files = () => $$('.list-pane [data-row=file]');
  const item = (id) => F().items.find((one) => one.id === Number(id));
  const find = (source, start) => F().items.find((one) => one.source === source && one.lead.startsWith(start));
  // 最底下那一条：分类、为什么收、复制路径、在访达中显示都在（摆法在 infoBar.sh）
  const bar = () => ['[data-row=categories] [data-act=cat]', '[data-row=reasons] [data-act=why]', '[data-act=copy]',
    '[data-act=reveal]'].every((one) => !!d('.pane-foot .info-bar ' + one));
  const goSource = (id) => { $(`.sb-nav [data-source="${id}"]`).click(); return true; };
  const open = (id) => { ($(`.list-pane [data-item-id="${id}"]`) ?? null)?.click(); return true; };
  const box = (el) => { const r = el.getBoundingClientRect(); return { x: Math.round(r.left), y: Math.round(r.top), w: Math.round(r.width), h: Math.round(r.height), r: Math.round(r.right), b: Math.round(r.bottom) }; };
  const px = (name, el) => S.px(name, el);
  const tb = () => d('.tb');
  const titleOn = () => tb()?.dataset.title === 'on';
  // 页面停稳了：会停的动画都放完（一直转的不算）；右下角的提示条另是一层，不挪详情里的东西，不算（待定第 06 张）
  const still = () => document.getAnimations().every((one) => one.playState !== 'running' || one.timeline !== document.timeline
    || one.effect?.getComputedTiming().endTime === Infinity || !!one.effect?.target?.closest?.('.toasts'));
  /** 正在放的动画（没过时印出来看是哪一个没停） */
  const moving = () => document.getAnimations().filter((one) => one.playState === 'running' && one.timeline === document.timeline
    && one.effect?.getComputedTiming().endTime !== Infinity).map((one) => {
    const at = one.effect?.target, ms = (n) => Math.round(n ?? -1);
    return `${at?.getAttribute?.('class') ?? '?'}：${one.animationName ?? one.transitionProperty ?? '动画'}「${(at?.textContent ?? '').slice(0, 30)}」` +
      `（走到 ${ms(one.currentTime)}／${ms(one.effect?.getComputedTiming().endTime)} 毫秒，开始于 ${ms(one.startTime)}，` +
      `还在页面上 ${at?.isConnected}，页面时钟 ${ms(document.timeline.currentTime)}，${document.visibilityState}）`;
  });
  const full = async (on) => { if ((S.detail() === 'full') !== on) { S.fullKey(); await wait(900); } return true; };
  // 这一点上露出来的是滚动区里的哪样东西（不算浮在上面的工具栏）
  const under = (x, y) => document.elementsFromPoint(x, y).find((el) => page()?.contains(el));
  // 正文那一栏的内容区（去掉两边留的）
  const inner = (el) => { const r = el.getBoundingClientRect(), s = getComputedStyle(el); return { x: Math.round(r.left + parseFloat(s.paddingLeft)), w: Math.round(r.width - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight)) }; };
  // 从头滚到底，每停一下量播放区：上沿一直在工具栏下面同一处；高 = 原来的高减去滚过的距离、最矮半个看得见的高；宽按比例、居中；缩的时候标题紧跟着它的下沿
  const walk = async (r) => {
    const sc = page(), bad = [], seen = [];
    const top0 = parseFloat(getComputedStyle(sc).paddingTop) + px('--list-top') + px('--wall-top');
    const vis = () => sc.clientHeight - parseFloat(getComputedStyle(sc).paddingTop);
    const m = parseFloat(getComputedStyle(d('.vd-title')).marginTop);
    for (const want of [0, 150, 400, 800, 1600, 1e5]) {
      sc.scrollTop = want; await wait(120);
      // 对不上就再量，最多 5 秒：机器很挤时连着几帧都没重画，看着像停稳了、其实还没动（待定第 205 张）
      const until = performance.now() + 5000;
      let said, size;
      do {
        await settle(); said = [];
        const s = Math.round(sc.scrollTop), base = sc.getBoundingClientRect().top;
        const pl = d('.vd-player').getBoundingClientRect(), col = d('.vd-pad').getBoundingClientRect();
        const big = Math.min(col.width / r, vis() - px('--video-title-room')), h = Math.max(Math.min(big, vis() / 2), big - s);
        const gap = d('.vd-title').getBoundingClientRect().top - pl.bottom, mid = pl.left + pl.width / 2 - (col.left + col.width / 2);
        size = `滚 ${s}：${Math.round(pl.width)}×${Math.round(pl.height)}`;
        if (Math.abs(pl.top - base - top0) > 1) said.push(`滚 ${s} 时上沿在 ${Math.round(pl.top - base)}，应该 ${top0}`);
        if (Math.abs(pl.height - h) > 1) said.push(`滚 ${s} 时高 ${Math.round(pl.height)}，应该 ${Math.round(h)}`);
        if (Math.abs(pl.width - pl.height * r) > 1) said.push(`滚 ${s} 时 ${Math.round(pl.width)}×${Math.round(pl.height)} 不是视频的比例`);
        if (Math.abs(mid) > 1) said.push(`滚 ${s} 时偏离中线 ${mid.toFixed(1)}`);
        if (big - s > vis() / 2 && Math.abs(gap - m) > 1) said.push(`滚 ${s} 时标题离它下沿 ${Math.round(gap)}，应该 ${m}`);
      } while (said.length && performance.now() < until);
      bad.push(...said); seen.push(size);
    }
    sc.scrollTop = 0;
    return bad.length ? [...bad, seen.join('，')] : [];
  };
  // 滚到底以后：缩小的播放区两边是纸；钻到它底下（连同工具栏那一条）的字看不见、点不到；露在它下面的照常点得到
  const covered = async () => {
    const sc = page(); sc.scrollTop = 1e5; await wait(150); await settle();
    const stage = d('.vd-stage'), pl = d('.vd-player').getBoundingClientRect(), s = stage.getBoundingClientRect(), sr = sc.getBoundingClientRect(), col = d('.vd-pad').getBoundingClientRect();
    const side = under(pl.left - 6, pl.top + pl.height / 2);
    const x = col.left + 20, lines = dd('.vd-line').map((l) => ({ l, r: l.getBoundingClientRect() }));
    const inside = lines.filter(({ r }) => r.top >= sr.top && r.bottom <= s.bottom);
    const shown = lines.filter(({ r }) => r.top >= s.bottom + px('--sp-16') && r.bottom <= sr.bottom);
    const peek = inside.filter(({ l, r }) => { const e = under(x, r.top + r.height / 2); return e && l.contains(e); }).length;
    const blocked = shown.filter(({ l, r }) => { const e = document.elementFromPoint(x, r.top + r.height / 2); return !e || !l.contains(e); }).length;
    const out = { narrow: pl.width < col.width - 12, side: side === stage, inside: inside.length, peek, shown: shown.length, blocked };
    sc.scrollTop = 0;
    return out;
  };
  // 作者那一行看不见了（钻到停住的视频底下，或滚过工具栏）就淡入，露出来就藏起来——一点点往下滚、再滚回来，每一步都对得上
  const drawn = () => Promise.race([new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))), wait(200)]);
  const author = async () => {
    const sc = page(), bad = [], down = [...Array(61).keys()].map((n) => n * 15);
    const seen = () => {
      const hd = d('[data-author-head]').getBoundingClientRect(), line = Math.max(d('.vd-stage').getBoundingClientRect().bottom, tb().getBoundingClientRect().bottom);
      return { edge: Math.abs(hd.bottom - line) < 2, gone: hd.bottom < line };
    };
    for (const want of [...down, ...[...down].reverse()]) {
      sc.scrollTop = want; await drawn();
      // 等页面跟上这一下滚动：机器忙时滚动事件、重画会晚过两帧，量到的还是上一下的（待定第 10 张）；等够一秒还对不上才算错
      let now = seen();
      for (let n = 0; n < 20 && !now.edge && now.gone !== titleOn(); n++) { await wait(50); now = seen(); }
      if (now.edge) continue;
      if (now.gone !== titleOn()) bad.push(`滚 ${Math.round(sc.scrollTop)}：作者那一行${now.gone ? '看不见了' : '还看得见'}，工具栏${titleOn() ? '写着' : '没写'}作者`);
      if (bad.length === 3) break;  // 每处要等满一秒：全错时一百多处等下来，会报成「命令超时」，看不出错在哪
    }
    sc.scrollTop = 0;
    return bad;
  };
  const toasts = () => $$('.toast').map((x) => x.textContent).join(' // ');
  const lastToast = () => $$('.toast').at(-1)?.textContent ?? '';
  const sent = (type) => F().sent.filter((m) => m.type === type).at(-1) ?? null;
  const dt = (...fs) => { const x = new DataTransfer(); fs.forEach((f) => x.items.add(f)); return x; };
  const fire = (type, x, el = $('.list-pane .scroller')) => el.dispatchEvent(new DragEvent(type, { dataTransfer: x, bubbles: true, cancelable: true }));
  const veil = () => $('.drop-veil')?.hasAttribute('data-on') ?? false;
  return { d, dd, bar, page, cards, files, item, find, goSource, open, box, px, tb, titleOn, still, moving, full, under, inner, walk, covered, author,
    toasts, lastToast, sent, dt, fire, veil, wait };
})();
JS
)" >/dev/null
M=window.__md
if section 1 视频网格、浮在顶上; then
expect "侧栏照来源名单的顺序列出收过的：YouTube、抖音、哔哩哔哩、视频、文件也在名单的位置上（X 在最上面，文件在最后）" "JSON.stringify($S.sources()) === JSON.stringify(['x', 'reddit', 'ins', 'youtube', 'wechat', 'xhs', 'douyin', 'bili', 'video', 'web', 'file']) || JSON.stringify($S.sources())"

# —— 视频网格
ab eval "$M.goSource('youtube')" >/dev/null
expect "点侧栏的 YouTube：一张张视频卡片，进来自动打开第一张" "$M.cards().length > 0 && $S.detail() === 'split' && !!$M.d('.video-detail')"
expect "卡片一排排对齐：同一排上沿一样高，几列一样宽、列宽在 240～300 之间（防按瀑布流错开排）" "(() => { const c = $M.cards().map((one) => one.getBoundingClientRect()); const tops = [...new Set(c.map((r) => Math.round(r.top)))]; const first = c.filter((r) => Math.round(r.top) === tops[0]); return first.length > 1 && new Set(c.map((r) => Math.round(r.width))).size === 1 && c[0].width >= $M.px('--video-col-min') - 0.5 && c[0].width <= $M.px('--video-col-max') + 0.5; })() || JSON.stringify($M.cards().slice(0, 4).map((one) => $M.box(one)))"
y1=$(ab eval "$M.find('youtube', 'I built a menu bar').id" | tr -d '"')
check "一张卡片：16:9 的封面、右下角时长胶囊、两行以内的标题、下面头像、作者和收藏时间" "(() => { const c = $S.\$('.list-pane [data-item-id=\"$y1\"]'), \
  cv = c.querySelector('.card-img').getBoundingClientRect(), t = c.querySelector('.card-title'); return Math.abs(cv.width / cv.height - 16 / 9) < 0.02 \
  && c.querySelector('.card-dur')?.textContent === $M.item($y1).video.duration \
  && t.getBoundingClientRect().height <= 2 * parseFloat(getComputedStyle(t).lineHeight) + 1 \
  && c.querySelector('.card-who').textContent === $M.item($y1).author_name && !!c.querySelector('.card-meta .avatar') && !!c.querySelector('.card-time'); })()"
check "播放的圆平时藏着，只是提示这是视频（点卡片任何地方都是打开）" "getComputedStyle($S.\$('.list-pane [data-item-id=\"$y1\"] .card-play')).opacity === '0' \
  && getComputedStyle($S.\$('.list-pane [data-item-id=\"$y1\"] .card-play')).pointerEvents === 'none'"
ab eval "$M.goSource('bili')" >/dev/null
# 简介出来了才算要到了详情（.vd-trans 在详情没到时本来就没有）
expect "哔哩哔哩没有文字稿的：「文字稿」那一段和别的平台一样，没设识别服务的说先去设置（防：说成「本地语音识别未就绪」）" \
  "!!$M.d('.vd-sum') && $M.d('.vt-body')?.dataset.transcript === 'unset' && !$M.d('.vd-callout') \
   || JSON.stringify({ sum: !!$M.d('.vd-sum'), trans: !!$M.d('.vd-trans') })"
ab eval "$M.goSource('douyin')" >/dev/null
expect "抖音是竖屏：封面竖着（3:4）、列窄一些（170～210）" "(() => { const c = $M.cards()[0]?.querySelector('.card-img')?.getBoundingClientRect(); return !!c \
  && Math.abs(c.width / c.height - 3 / 4) < 0.02 && $M.cards()[0].getBoundingClientRect().width <= $M.px('--video-tall-col-max') + 0.5; })()"

# —— 视频浮在顶上
v1=$(ab eval "$M.find('douyin', '三分钟看懂').id" | tr -d '"')
ab eval "$M.open($v1)" >/dev/null
expect "抖音「三分钟看懂…」的文字稿是全的，能一直往下滚" "$M.dd('.vd-line').length >= 30"
expect "竖屏视频一打开：播放区最高到看得见的高度减去给标题、作者留的一截，标题和作者一打开就看得到" "(() => { const sc = $M.page(), vis = sc.clientHeight - parseFloat(getComputedStyle(sc).paddingTop), h = $M.d('.vd-player').getBoundingClientRect().height; return Math.abs(h - Math.min($M.d('.vd-pad').getBoundingClientRect().width * 16 / 9, vis - $M.px('--video-title-room'))) <= 1 && $M.d('[data-author-head]').getBoundingClientRect().bottom <= sc.getBoundingClientRect().bottom; })()"
check "抖音分栏：往下滚时播放区停在工具栏下面，滚多少缩多少、最矮半个窗口高，宽高按 9:16、居中，缩的时候标题紧跟着它" "(async () => { const bad = await $M.walk(9 / 16); return !bad.length || JSON.stringify(bad); })()"
check "抖音分栏：缩小后两边露出的是纸；钻到播放区、工具栏底下的文字稿看不见、点不到；露在下面的照常点得到" "(async () => { const c = await $M.covered(); return (c.narrow && c.side && c.inside >= 3 && !c.peek && c.shown >= 3 && !c.blocked) || JSON.stringify(c); })()"
check "抖音分栏：作者那一行一钻到停住的视频底下，工具栏就淡入作者；滚回来露出这一行，又藏起来" "(async () => { const bad = await $M.author(); return !bad.length || JSON.stringify(bad); })()"
ab eval "$M.full(true)" >/dev/null
expect "铺满窗口" "$S.detail() === 'full' && $M.still()"
check "抖音铺满：一样停在工具栏下面、跟着缩" "(async () => { const bad = await $M.walk(9 / 16); return !bad.length || JSON.stringify(bad); })()"
ab eval "$M.full(false)" >/dev/null
# 没过时印出是没退出来（detail 还是 full），还是有动画没停（待定第 06 张：PR #137、#138 两回都卡在这一句）
expect "退出铺满" "($S.detail() === 'split' && $M.still()) || JSON.stringify({ detail: $S.detail(), moving: $M.moving(), focus: document.activeElement?.className ?? null })"
no_page_errors "视频和文件页：视频网格、浮在顶上"
fi

if section 2 播放区、信息行、本机的视频; then
# —— 播放区角上的胶囊、信息行、点封面和文字稿（YouTube）
# YouTube 嵌着放（YouTube这条线第 05 张）：假桥给每个 YouTube 视频指向检查摆着的假中转页（checks/pages/youtube-relay.html，和窗口同一个来源），
# localStorage 的 fakeYoutube 叫它说 YouTube 不给放（blocked）、没联网（offline）。先看不给放时换回的封面，再看没联网、再试一回、嵌着放
ab eval "localStorage.setItem('fakeYoutube', 'blocked'); true" >/dev/null
ab eval "$M.goSource('youtube')" >/dev/null
y1=$(ab eval "$M.find('youtube', 'I built a menu bar').id" | tr -d '"')
ab eval "$M.open($y1)" >/dev/null
expect "YouTube「I built a menu bar…」打开了，YouTube 不给放：播放区换回封面加播放的圆" \
  "!!$M.d('.vd-poster[data-phase=blocked] .vd-play') && $M.d('.vd-title')?.textContent === $M.item($y1).video.title"
check "播放区角上：左下「去 YouTube 看」、右下时长，同一种胶囊一样高，离两条边都是 12（防贴边、两个不一样大）" "(() => {
  const p = $M.d('.vd-player').getBoundingClientRect(), s = $M.d('.vd-src').getBoundingClientRect();
  const t = $M.d('.vd-dur').getBoundingClientRect(), g = $M.px('--sp-12');
  const gaps = [s.left - p.left, p.bottom - s.bottom, p.right - t.right, p.bottom - t.bottom];
  return ($M.d('.vd-src').textContent === '去 YouTube 看' && $M.d('.vd-dur').textContent === $M.item($y1).video.duration
    && gaps.every((x) => Math.abs(x - g) < 1) && Math.abs(s.height - t.height) < 0.5)
    || JSON.stringify({ p: $M.box($M.d('.vd-player')), s: $M.box($M.d('.vd-src')), t: $M.box($M.d('.vd-dur')) });
})()"
check "信息行：头像和作者名、平台、收藏于哪天、时长在一行" "(() => { const m = $M.d('.vd-meta'), facts = [...m.querySelectorAll('.vd-fact')].map((f) => f.textContent); return !!m.querySelector('.vd-av .avatar, .vd-av') && m.querySelector('.vd-name')?.textContent === $M.item($y1).author_name && facts.includes('YouTube') && facts.some((f) => /^收藏于 \\d+月\\d+日$/.test(f)) && facts.includes('时长 ' + $M.item($y1).video.duration); })() || $M.d('.vd-meta').textContent"
expect "最底下那一条也有：分类、为什么收、复制路径、在访达中显示（防：视频看不出在哪个分类、找不到文件）" "$M.bar()"
# 样例的信息行在分栏里一行放得下：把正文那一栏临时收窄到 260（窗口变窄时详情会换成盖在上面的一栏，反而更宽）
ab eval "$M.d('.video-detail').style.width = '260px'" >/dev/null
expect "正文那一栏窄了：信息行放不下就折行" "(() => { const f = [...$M.dd('.vd-meta .vd-fact')].map((x) => Math.round(x.getBoundingClientRect().top)); return new Set(f).size > 1; })()"
check "折行按段折：每一段都不从中间断开，头像和第一段在同一行，没有一段伸出正文那一栏" "(() => { const m = $M.d('.vd-meta'), lh = parseFloat(getComputedStyle(m).lineHeight), av = m.querySelector('.vd-av').getBoundingClientRect(), col = $M.d('.video-detail').getBoundingClientRect(), f = [...m.querySelectorAll('.vd-name, .vd-fact')].map((x) => x.getBoundingClientRect()); return (f.every((r) => r.height < lh * 1.5 && r.right <= col.right + 0.5) && Math.abs((f[0].top + f[0].bottom) / 2 - (av.top + av.bottom) / 2) < 2) || JSON.stringify(f.map((r) => [Math.round(r.left), Math.round(r.top), Math.round(r.right)])); })()"
ab eval "$M.d('.video-detail').style.width = ''" >/dev/null
ab eval "$M.d('.vd-poster').click()" >/dev/null
expect "YouTube 不给放时点封面：交给浏览器打开原视频播" "$M.sent('open')?.url === $M.item($y1).url"
ab eval "$M.dd('.vd-line').find((l) => l.querySelector('.vd-t').textContent === '06:15').click()" >/dev/null
expect "YouTube 不给放时点文字稿「06:15」那一句：用浏览器打开、从那一句开始（YouTube 的网址带上 t=375s）" \
  "($M.sent('open')?.url ?? '').includes('t=375s') || JSON.stringify($M.sent('open'))"
# 没联网：换到别的视频再回来，框重新开
y2=$(ab eval "[...$M.cards()].map((c) => c.closest('[data-item-id]')?.dataset.itemId).find((id) => id && id !== '$y1')" | tr -d '"')
ab eval "localStorage.setItem('fakeYoutube', 'offline'); $M.open($y2)" >/dev/null
expect "换到另一个 YouTube 视频" "$M.d('.vd-title')?.textContent === $M.item($y2).video.title"
ab eval "$M.open($y1)" >/dev/null
expect "没联网（YouTube 的播放器程序要不来）：封面左下写「联网后才能放」" \
  "$M.d('.vd-poster')?.dataset.phase === 'offline' && $M.d('.vd-src')?.textContent === '联网后才能放' && $M.d('.vd-title')?.textContent === $M.item($y1).video.title"
opens=$(ab eval "window.__fakeShell.sent.filter((m) => m.type === 'open').length")
ab eval "localStorage.removeItem('fakeYoutube'); $M.d('.vd-poster').click(); true" >/dev/null
expect "联网了点封面：再试一回、不去浏览器，嵌着的播放器开起来、能放了" \
  "$M.d('.vd-yt')?.dataset.phase === 'ready' && window.__fakeShell.sent.filter((m) => m.type === 'open').length === $opens"
expect "嵌着的播放器铺满播放区（和播放区一样大），框里是这一条的中转页，能放了框淡出来" "(() => { const p = $M.box($M.d('.vd-player')), f = $M.d('.vd-yt-frame');
  const r = $M.box(f), got = { p, r, src: f.src, opacity: getComputedStyle(f).opacity };
  return (JSON.stringify(p) === JSON.stringify(r) && f.src.includes('youtube-relay.html?v=hm$y1') && got.opacity === '1') || JSON.stringify(got); })()"
ab eval "$M.dd('.vd-line').find((l) => l.querySelector('.vd-t').textContent === '06:15').click()" >/dev/null
expect "点文字稿「06:15」那一句：嵌着的播放器跳到第 375 秒接着放，不去浏览器" \
  "(JSON.stringify($M.d('.vd-yt-frame').contentWindow.seeks) === '[375]'
    && window.__fakeShell.sent.filter((m) => m.type === 'open').length === $opens) || JSON.stringify($M.d('.vd-yt-frame').contentWindow.seeks)"

# —— 本机的视频（自己拖进来的）
ab eval "$M.goSource('video')" >/dev/null
lv=$(ab eval "$M.find('video', '线下分享会录像').id" | tr -d '"')
ab eval "$M.open($lv)" >/dev/null
expect "「视频」里打开「线下分享会录像…」：播放区左下写「本机文件」" "$M.d('.vd-src')?.textContent === '本机文件' && $M.d('.vd-title')?.textContent === $M.item($lv).video.title"
check "本机视频的信息行：文件图标、类型、大小、时长、添加于哪天，没有作者" "(() => { const facts = $M.dd('.vd-meta .vd-fact').map((f) => f.textContent); return (!!$M.d('.vd-file-ic') && !$M.d('.vd-name') && facts[0] === 'MP4' && facts[1] === '860 MB' && facts.includes('时长 48:10') && facts.some((f) => /^添加于 \\d+月\\d+日$/.test(f))) || JSON.stringify(facts); })()"
check "卡片下面那一行：本机的没有作者，写「类型 · 大小」和添加时间" "$S.\$('.list-pane [data-item-id=\"$lv\"] .card-who').textContent === 'MP4 · 860 MB' \
  && !$S.\$('.list-pane [data-item-id=\"$lv\"] .card-meta .avatar')"
ab eval "$M.page().scrollTop = 1e5" >/dev/null
check "本机的没有作者：往下滚工具栏也不写标题（文件名详情里大字写着）" "$M.wait(300).then(() => !$M.d('.tb-h'))"
check "工具栏的「打开原文」换成「用默认程序打开」，快捷键照旧" "(() => { const b = $M.d('.tb [data-tip=\"用默认程序打开\"]'); return !!b && b.dataset.tipKey === 'O'"\
" && !$M.d('.tb [data-tip^=\"在浏览器打开\"]') && !$M.d('.tb [data-tip=\"在访达中显示\"]'); })()"
ab eval "$M.d('.tb [data-tip=\"用默认程序打开\"]').click()" >/dev/null
expect "点「用默认程序打开」：只给编号叫外框开" "window.__fakeShell.sent.some((one) => one.type === 'reveal' && one.what === 'original' && one.item === $lv)"
ab eval "$M.d('.tb [data-tip=\"更多\"]').click()" >/dev/null
ab eval "[...document.querySelectorAll('[role=menuitem]')].find((one) => one.textContent.startsWith('在访达中显示')).click()" >/dev/null
expect "「更多」里还有「在访达中显示」，点了在访达里选中它（防：改叫法以后访达的入口没了）" "window.__fakeShell.revealed.at(-1) === $lv"
ab eval "$M.page().scrollTop = 0; $M.d('.vd-poster').click()" >/dev/null
expect "样例里的本机视频没有真文件：点播放说一声找不到文件，不是没反应" "$M.lastToast().includes('未找到此视频文件')"
no_page_errors "视频和文件页：播放区、信息行、本机的视频"
fi

if section 3 文件、PDF、MD、目录; then
# —— 文件一行、按文件名排
ab eval "$M.goSource('file')" >/dev/null
expect "点侧栏的「文件」：一行一个，7 个都在，进来打开第一个" "$M.files().length === 7 && !!$M.d('.file-detail')"
pdf=$(ab eval "$M.find('file', '一人公司第一年复盘').id" | tr -d '"')
md=$(ab eval "$M.find('file', 'Obsidian 写法示例').id" | tr -d '"')
check "PDF 那一行：左边红的「PDF」角标，和头像一样大；名字那里写「2.4 MB · 12 页」，标题是带后缀的文件名，下面一句话摘要，右边是添加的时候" "(() => {
  const r = $S.\$('.list-pane [data-item-id=\"$pdf\"]'), badge = r.querySelector('.file-badge'), text = (one) => r.querySelector(one)?.textContent;
  return (badge?.textContent === 'PDF' && badge.getBoundingClientRect().width === 40 && text('.item-row-name') === '2.4 MB · 12 页'
    && text('.item-row-lead') === '一人公司第一年复盘.pdf' && !!text('.item-row-rest') && !!text('.item-row-time')) || r.textContent; })()"
check "MD 那一行：蓝的「MD」角标，没有页数" "(() => { const r = $S.\$('.list-pane [data-item-id=\"$md\"]');
  return r.querySelector('.file-badge')?.textContent === 'MD' && !r.querySelector('.item-row-name').textContent.includes('页'); })()"
names_js="$M.files().map((r) => ({ r, top: r.getBoundingClientRect().top })).sort((a, b) => a.top - b.top).map(({ r }) => $M.item(r.dataset.itemId).file.name)"
check "排法按钮：前面上下两个箭头，后面一个时钟（现在按添加时间排），悬停写全" "$S.\$('.list-pane .file-sort').dataset.tip === '按添加时间排序，从新到旧 · 点按改为按文件名排序'"
ab eval "$S.\$('.list-pane .file-sort').click()" >/dev/null
expect "点一下：改按文件名排，A 到 Z、中文按拼音，按钮的说明跟着换" "(() => { const n = $names_js; return JSON.stringify(n) === JSON.stringify([...n].sort((a, b) => a.localeCompare(b, 'zh-Hans-CN', { numeric: true }))) && $S.\$('.list-pane .file-sort').dataset.tip.startsWith('按文件名排'); })() || JSON.stringify($names_js)"
ab eval "$S.\$('.list-pane .file-sort').click()" >/dev/null
expect "再点一下：回到按添加时间排，新的在上" "(() => { const t = $M.files().map((r) => ({ r, top: r.getBoundingClientRect().top })).sort((a, b) => a.top - b.top).map(({ r }) => Date.parse($M.item(r.dataset.itemId).saved_at)); return t.every((x, k) => !k || t[k - 1] >= x); })()"

# —— PDF
ab eval "$M.open($pdf)" >/dev/null
expect "打开 PDF：大标题、「一句话看懂」，下面一页一页" "$M.d('.file-title')?.textContent === '一人公司第一年复盘' && !!$M.d('.file-abstract') && $M.dd('.pdf-page').length >= 2"
check "PDF 最底下那一条也有：分类、为什么收、复制路径、在访达中显示（防：文件看不出在哪个分类、找不到文件）" "$M.bar()"
check "文件的详情：工具栏不写文件名（详情里大字写着），PDF 没有目录按钮" "!$M.d('.tb-h') && !$M.d('.tb .toc-button')"
check "PDF 每一页和上面的标题一样宽，是一张白纸带阴影，外面不垫灰底；页脚写「1 / 12」" "(() => { const pg = $M.dd('.pdf-page'), head = $M.d('.file-head').getBoundingClientRect(), st = getComputedStyle(pg[0]); return (pg.every((p) => Math.abs(p.getBoundingClientRect().width - head.width) < 1 && Math.abs(p.getBoundingClientRect().left - head.left) < 1) && st.backgroundColor === $S.color('--c-block') && st.boxShadow !== 'none' && getComputedStyle($M.d('.pdf-pages')).backgroundColor === 'rgba(0, 0, 0, 0)' && pg[0].querySelector('.pdf-no').textContent === '1 / 12') || JSON.stringify({ pages: pg.map((p) => $M.box(p)), head: $M.box($M.d('.file-head')), bg: st.backgroundColor }); })()"
check "工具栏的两组按钮贴着页的两边" "(() => { const caps = $M.dd('.tb .capsule').map((c) => c.getBoundingClientRect()), p = $M.d('.pdf-page').getBoundingClientRect(); return Math.abs(caps[0].left - p.left) < 1 && Math.abs(caps.at(-1).right - p.right) < 1; })() || JSON.stringify({ caps: $M.dd('.tb .capsule').map((c) => $M.box(c)), page: $M.box($M.d('.pdf-page')) })"

# —— MD 的写法
ab eval "$M.open($md)" >/dev/null
expect "打开「Obsidian 写法示例.md」：大标题是文件名去掉后缀，正文排好了" "$M.d('.file-title')?.textContent === 'Obsidian 写法示例' && !!$M.d('.md-body .md-table')"
check "MD 最底下也有那一条（防：只有 PDF 有，MD 没有）" "!!$M.d('.file-detail[data-kind=md] > .md-body') && $M.bar()"
check "开头 --- 包起来的属性区（标签、创建日期）不显示" "!$M.d('.md-body').textContent.includes('tags:') && !$M.d('.md-body').textContent.includes('created:')"
check "行内写法各排成各的：加粗、斜体、删除线、高亮、行内代码；同一段里换一行，排出来也换行" "(() => { const p = $M.d('.md-body > p'); return !!p && ['b', 'i', 's', 'mark', 'code', 'br'].every((t) => p.querySelector(t)); })()"
check "表格：3 列、表头下面 4 行，第二列照 :---: 居中" "(() => { const t = $M.d('.md-table table'); return t.querySelectorAll('thead th').length === 3 && t.querySelectorAll('tbody tr').length === 4 && getComputedStyle(t.querySelector('tbody td:nth-child(2)')).textAlign === 'center' && getComputedStyle(t.querySelector('tbody td:nth-child(3)')).textAlign !== 'center'; })()"
check "待办：5 项，做完的 2 项打了勾、字淡下去划掉；缩进的两项挂在上一项下面" "(() => { const t = $M.dd('.md-task'), done = t.filter((x) => x.hasAttribute('data-done')); return t.length === 5 && done.length === 2 && done.every((x) => getComputedStyle(x.querySelector('.md-task-t')).textDecorationLine.includes('line-through')) && t[3].getBoundingClientRect().left > t[2].getBoundingClientRect().left; })()"
check "分隔线、提示框（同一种浅灰底，图标 tip、note 蓝，warning 黄，danger 红）、没写标题的用类型名当标题、普通引用都排出来了" "(() => { const c = $M.dd('.md-callout'), title = (x) => x.querySelector('.md-callout-title').textContent; return (!!$M.d('.md-body hr') && JSON.stringify(c.map((x) => x.dataset.tone)) === '[\"tip\",\"tip\",\"warning\",\"danger\"]' && title(c[1]) === '笔记' && title(c[2]) === '注意' && new Set(c.slice(1).map((x) => getComputedStyle(x.querySelector('.md-callout-title .icon')).color)).size === 3 && $M.dd('.md-quote').length === 1) || JSON.stringify(c.map((x) => [x.dataset.tone, title(x)])); })()"
check "图片：网上的直接显示；笔记文件夹里的（拖进来的只有这一个文件）说未找到图片、写上名字" "(() => { const g = $M.dd('.md-img-gone').map((x) => x.textContent); return $M.dd('.md-img').length === 1 && g.length === 2 && g[0].includes('读书脑图.png') && g[1].includes('书页照片'); })() || JSON.stringify($M.dd('.md-img-gone').map((x) => x.textContent))"
ab eval "$M.dd('.md-link').find((a) => a.textContent === 'Obsidian 帮助').click()" >/dev/null
expect "点网址链接：交给浏览器打开" "$M.sent('open')?.url === 'https://help.obsidian.md'"
check "双链到没收过的笔记淡一些（周报模板收过、还没写的想法没收）" "(() => { const w = (t) => $M.dd('.md-wiki').find((a) => a.textContent === t); return !w('周报模板').hasAttribute('data-gone') && w('还没写的想法').hasAttribute('data-gone') && getComputedStyle(w('还没写的想法')).color !== getComputedStyle(w('周报模板')).color; })()"
ab eval "$M.dd('.md-wiki').find((a) => a.textContent === '还没写的想法').click()" >/dev/null
expect "点没收过的双链：说一声还没收、拖进来以后就能打开，不是没反应" "$M.lastToast().includes('尚未添加笔记「还没写的想法」')"
ab eval "$M.dd('.md-link').find((a) => a.textContent === '跳到表格').click()" >/dev/null
expect "点「跳到表格」（#表格）：滑到「表格」那一节，停在工具栏下面" "(() => { const h = $M.dd('.md-sec').find((s) => s.querySelector('h2').textContent === '表格'), sc = $M.page(), line = sc.getBoundingClientRect().top + parseFloat(getComputedStyle(sc).paddingTop) + $M.px('--sp-24'); return Math.abs(h.getBoundingClientRect().top - line) < 2 || h.getBoundingClientRect().top - line; })()"
ab eval "$M.dd('.md-wiki').find((a) => a.textContent === '周报模板').click()" >/dev/null
expect "点双链「周报模板」：打开收过的那一篇，列表里选中它" "$M.d('.file-title')?.textContent === '周报模板' && $S.\$('.list-pane [data-selected]')?.dataset.itemId === String($M.find('file', '周报模板').id)"

# —— 目录（MD）：窄时工具栏的按钮弹出小目录；铺满、放得下时左边一栏，按钮收起、展开它；滚到哪一节亮哪一节
ab eval "$M.open($md)" >/dev/null
expect "回到「Obsidian 写法示例」，工具栏多一颗目录按钮（分栏时放不下左边那一栏，没按下）" "$M.d('.file-title')?.textContent === 'Obsidian 写法示例' && !!$M.d('.tb .toc-button') && !$M.d('.toc-side') && $M.d('.tb .toc-button').getAttribute('aria-pressed') === null"
ab eval "$M.d('.tb .toc-button').click()" >/dev/null
toc_names="['Obsidian 写法示例', '链接', '表格', '待办', '图片', '提示框']"
expect "点目录按钮：弹出小目录，标题和五节都在，次序和正文一样" "JSON.stringify($S.\$\$('.toc-pop .toc-link').map((a) => a.textContent)) === JSON.stringify($toc_names) || JSON.stringify($S.\$\$('.toc-pop .toc-link').map((a) => a.textContent))"
ab eval "$S.\$\$('.toc-pop .toc-link').find((a) => a.textContent === '待办').click()" >/dev/null
expect "点「待办」：小目录先关上，正文滑到「待办」那一节" "!$S.\$('.toc-pop') && (() => { const h = $M.dd('.md-sec').find((s) => s.querySelector('h2').textContent === '待办'), sc = $M.page(), line = sc.getBoundingClientRect().top + parseFloat(getComputedStyle(sc).paddingTop) + $M.px('--sp-24'); return Math.abs(h.getBoundingClientRect().top - line) < 2 || h.getBoundingClientRect().top - line; })()"
ab eval "$M.full(true)" >/dev/null
# 没过时把几样分开印出来，还有正在放的动画是哪几个（待定第 06 张：偶发等满 25 秒还是 false，截图上看五样又都对）
expect "铺满窗口：左边一栏目录，亮着「待办」，目录按钮按下去了" "(() => { const s = { detail: $S.detail(), still: $M.still(), side: !!$M.d('.toc-side'), on: $M.d('.toc-side .toc-link[data-on]')?.textContent ?? null, pressed: $M.d('.tb .toc-button')?.getAttribute('aria-pressed') ?? '没有按钮' }; return (s.detail === 'full' && s.still && s.side && s.on === '待办' && s.pressed === 'true') || JSON.stringify({ ...s, top: Math.round($M.page().scrollTop), moving: $M.moving() }); })()"
check "正文那一栏还在正中（目录在左边另占一栏，不把正文往右推）" "(() => { const m = $M.d('.toc-main').getBoundingClientRect(), p = $M.page().getBoundingClientRect(); return Math.abs((m.left + m.right) / 2 - (p.left + p.right) / 2) < 2 || JSON.stringify({ main: $M.box($M.d('.toc-main')), page: $M.box($M.page()) }); })()"
ab eval "$M.page().scrollTop = 0" >/dev/null
expect "滚回最上面：亮的换成标题那一项" "$M.d('.toc-side .toc-link[data-on]')?.textContent === 'Obsidian 写法示例'"
ab eval "(() => { const h = $M.dd('.md-sec').find((s) => s.querySelector('h2').textContent === '图片'); $M.page().scrollTop += h.getBoundingClientRect().top - $M.page().getBoundingClientRect().top - parseFloat(getComputedStyle($M.page()).paddingTop); })()" >/dev/null
expect "滚到「图片」那一节：目录跟着亮「图片」，左边的竖条移到它旁边" "$M.d('.toc-side .toc-link[data-on]')?.textContent === '图片' && $M.still() && (() => { const on = $M.d('.toc-side .toc-link[data-on]').getBoundingClientRect(), bar = $M.d('.toc-side .toc-ind').getBoundingClientRect(); return (Math.abs(bar.top - on.top) < 2 && Math.abs(bar.height - on.height) < 2) || JSON.stringify({ on: $M.box($M.d('.toc-side .toc-link[data-on]')), bar: $M.box($M.d('.toc-side .toc-ind')) }); })() || $M.d('.toc-side .toc-link[data-on]')?.textContent"
x0=$(ab eval "Math.round($M.d('.toc-main').getBoundingClientRect().left)")
ab eval "$M.d('.tb .toc-button').click()" >/dev/null
expect "按目录按钮：左边那一栏收起来，正文不动，按钮弹起" "!$M.d('.toc-side') && $M.still() && Math.round($M.d('.toc-main').getBoundingClientRect().left) === $x0 && $M.d('.tb .toc-button').getAttribute('aria-pressed') === 'false'"
ab eval "$M.d('.tb .toc-button').click()" >/dev/null
expect "再按：又展开" "!!$M.d('.toc-side') && $M.d('.tb .toc-button').getAttribute('aria-pressed') === 'true'"
ab eval "$M.full(false)" >/dev/null
# 没过时印出是没退出来（detail 还是 full），还是有动画没停（待定第 06 张：PR #137、#138 两回都卡在这一句）
expect "退出铺满" "($S.detail() === 'split' && $M.still()) || JSON.stringify({ detail: $S.detail(), moving: $M.moving(), focus: document.activeElement?.className ?? null })"
no_page_errors "视频和文件页：文件、PDF、MD、目录"
fi

if section 4 拖文件进窗口; then
ab eval "$M.goSource('file')" >/dev/null
expect "到「文件」（检查自己的准备）" "$M.files().length === 7 && !!$M.d('.file-detail')"
# —— 拖文件进窗口
expect "还没拖：没有蒙层" "!$M.veil()"
ab eval "window.__drag = $M.dt(new File(['# 会议记录'], '会议记录.md')); $M.fire('dragenter', window.__drag)" >/dev/null
expect "从访达拖文件进窗口：整个窗口蒙一层，中间说「松开即可添加到 himind」和哪种放到哪" \
  "$M.veil() && getComputedStyle($S.\$('.drop-veil')).opacity === '1' && $S.\$('.drop-title').textContent === '松开即可添加到 himind' \
    && $S.\$('.drop-note').textContent.includes('PDF、MD、Word 和 TXT 将添加到「文件」')"
check "蒙层盖在整个窗口上面（侧栏、列表、详情都在底下），自己点不到（松手由窗口接）" "(() => { const r = $S.\$('.drop-veil').getBoundingClientRect(); return r.width === innerWidth && r.height === innerHeight && getComputedStyle($S.\$('.drop-veil')).pointerEvents === 'none'; })()"
ab eval "$M.fire('dragenter', window.__drag, $S.\$('.sb-nav')); $M.fire('dragleave', window.__drag)" >/dev/null
check "在窗口里从一处挪到另一处：蒙层不闪（进出成对数）" "$M.veil()"
ab eval "$M.fire('dragleave', window.__drag, $S.\$('.sb-nav'))" >/dev/null
expect "拖出窗口：蒙层没了" "!$M.veil()"
ab eval "(() => { const row = $M.files()[0]; row.dispatchEvent(new DragEvent('dragstart', { dataTransfer: new DataTransfer(), bubbles: true })); $M.fire('dragenter', window.__drag); })()" >/dev/null
check "页面里自己拖起来的（行、图片、文字）不算，不出蒙层" "$M.wait(200).then(() => !$M.veil())"
ab eval "(() => { $M.fire('dragleave', window.__drag); $M.files()[0].dispatchEvent(new DragEvent('dragend', { bubbles: true })); })()" >/dev/null
ab eval "(() => { const stop = (e) => e.preventDefault(); addEventListener('dragstart', stop, true);
  $M.files()[0].dispatchEvent(new DragEvent('dragstart', { dataTransfer: new DataTransfer(), bubbles: true, cancelable: true }));
  removeEventListener('dragstart', stop, true); $M.fire('dragenter', window.__drag); })()" >/dev/null
expect "页面里那一下拖被拦下了（按住一条拖去分类）：之后从访达拖文件照样蒙一层（防：记着「在拖页面里的」，外面的文件从此不理）" "$M.veil()"
ab eval "$M.fire('dragleave', window.__drag); true" >/dev/null
expect "拖出去，蒙层没了" "!$M.veil()"
ab eval "(() => { const x = $M.dt(new File(['zip'], '素材包.zip', { type: 'application/zip' }), new File(['doc'], '合同.doc'));
  $M.fire('dragenter', x); $M.fire('drop', x); })()" >/dev/null
expect "松手的是收不了的（压缩包）：蒙层没了，说一声收不了、现在只收什么" \
  "!$M.veil() && $M.toasts().includes('「素材包.zip」无法添加：仅支持视频、图片、PDF、MD、Word 和 TXT')"
expect "一起拖来的老的 .doc 单独说怎么办（防：只说收不了，用户不知道另存一下就行）" \
  "$M.toasts().includes('不支持旧版 .doc 格式，请用 Word 另存为 .docx 后重新添加')"
ab eval "$M.goSource('youtube')" >/dev/null
expect "先去 YouTube" "!!$M.d('.video-detail')"
ab eval "(() => { const x = $M.dt(new File(['---\ntags: [会]\n---\n# 周会记录\n\n今天定了三件事：**先做**目录。\n\n## 一'], '周会记录.md', { type: '' })); $M.fire('dragenter', x); $M.fire('drop', x); })()" >/dev/null
expect "松手一个 MD：收进「文件」，跳过去、打开它，右下角说「已添加「周会记录.md」」" "$S.\$('.list-pane .tb-h')?.textContent === '全部文件' && $M.d('.file-title')?.textContent === '周会记录' && $M.lastToast().includes('已添加「周会记录.md」')"
check "收进来的 MD 那一行排在最上面，摘要是正文的第一句（不是属性区、不是标题）" "(() => { const r = $M.files().sort((a, \
  b) => a.getBoundingClientRect().top - b.getBoundingClientRect().top)[0]; return r.querySelector('.item-row-lead').textContent === '周会记录.md' \
  && r.querySelector('.item-row-rest')?.textContent === '今天定了三件事：先做目录。'; })() || $M.files()[0].textContent"
ab eval "(() => { const x = $M.dt(new File(['纪要第一段'], '纪要.docx', { type: '' })); $M.fire('dragenter', x); $M.fire('drop', x); })()" >/dev/null
expect "松手一个 Word：收进「文件」、打开它；列表和详情的角标写 DOC（防：四个字母挤满小卡片）" \
  "$M.d('.file-title')?.textContent === '纪要' && $M.d('.file-badge[data-big]')?.textContent === 'DOC' \
    && $M.files().some((r) => r.querySelector('.item-row-lead')?.textContent === '纪要.docx' && r.querySelector('.file-badge')?.textContent === 'DOC')"
ab eval "(() => { const x = $M.dt(new File(['a'], '片头.mp4', { type: 'video/mp4' }), new File(['b'], '片尾.mov', { type: 'video/quicktime' })); $M.fire('dragenter', x); $M.fire('drop', x); })()" >/dev/null
expect "一次松手两个视频：收进「视频」、打开第一个，用 himind 的播放器直接播；右下角说「已添加 2 个文件」" "$M.d('.vd-title')?.textContent === '片头' && !!$M.d('.vd-player[data-live] .player video') && $M.lastToast().includes('已添加 2 个文件')"

# —— 正式版收视频、图片、PDF、MD、Word、TXT
open_shell "?sources=all&live"
expect "照正式版的样子（?live）" "$S.rows().length > 0"
# 页面里拖一个文件进来（dragenter）、松手（drop）
live_fire() {
  ab eval "$S.\$('.list-pane .scroller').dispatchEvent(new DragEvent('$1', { dataTransfer: window.__live, bubbles: true, cancelable: true }))" >/dev/null
}
live_toast="[...document.querySelectorAll('.toast')].at(-1)?.textContent"
live_say() { ab eval "window.__fakeShell.localFiles($1)" >/dev/null }
ab eval "window.__live = new DataTransfer(); window.__live.items.add(new File(['a'], '素材.zip', { type: 'application/zip' }))" >/dev/null
live_fire dragenter
expect "正式版蒙层说现在能收的几种、各放到哪一栏" \
  "$S.\$('.drop-veil')?.hasAttribute('data-on') \
    && $S.\$('.drop-note').textContent === '视频将添加到「视频」，图片将添加到「图片」，PDF、MD、Word 和 TXT 将添加到「文件」'"
live_fire drop
expect "松手一个收不了的（压缩包）：说一声现在只收什么" "$live_toast.includes('「素材.zip」无法添加：仅支持视频、图片、PDF、MD、Word 和 TXT')"
ab eval "window.__live = new DataTransfer(); window.__live.items.add(new File(['%PDF-1.4'], '扫描的合同.pdf', { type: 'application/pdf' }))" >/dev/null
live_fire dragenter
live_fire drop
expect "正式版松手一个扫描件：收进「文件」、打开它，标题下面写明搜不到里面的字，下面是系统的 PDF 预览（防：照收了却不告诉用户搜不到）" \
  "$S.\$('.file-title')?.textContent === '扫描的合同' && $S.\$('.file-note')?.textContent === '文件中没有可识别的文字（可能是扫描件），其内容无法搜索。' \
    && !!$S.\$('.pdf-frame') && !$S.\$('.file-abstract')"
ab eval "$S.\$('.pdf-box').style.width = '300px'" >/dev/null
expect "框变窄了（拖分隔线、缩小窗口）：里面整个按比例缩进来，不重新载入（防：系统的预览不跟着重排，纸张右边的字被切掉）" \
  "Math.abs($S.\$('.pdf-frame').getBoundingClientRect().width - 300) < 1 && $S.\$('.pdf-frame').style.transform.startsWith('scale(')
    && parseFloat($S.\$('.pdf-frame').style.width) > 300"
ab eval "$S.\$('.pdf-box').style.width = ''" >/dev/null
expect "框回到原来那么宽：不缩了" "!$S.\$('.pdf-frame').style.transform"
# 1×1 的一张真图
dot="iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
dot_bytes="Uint8Array.from(atob('$dot'), (c) => c.charCodeAt(0))"
ab eval "window.__live = new DataTransfer(); window.__live.items.add(new File([$dot_bytes], '夜景.png', { type: 'image/png' }))" >/dev/null
live_fire dragenter
live_fire drop
dot_shown="$S.\$('.list-pane .tb-h')?.textContent === '全部图片' && $S.\$('.photo-facts b')?.textContent === '夜景' && !!$S.\$('.photo-big')"
expect "正式版松手一张图：跳到「图片」、放大打开它，底下写着名字、说已添加" \
  "$dot_shown && $live_toast.includes('已添加「夜景.png」')"
live_say "{ type: 'adding', done: 0, total: 3, progress: 0.42, name: '旅行 vlog.mov' }"
expect "拷得久的：过一会儿侧栏底下出一行「正在添加 1/3 · 42%」" "$S.\$('[data-task=adding]')?.textContent === '正在添加 1/3 · 42%'"
ab eval "$S.\$('.sb-task').click()" >/dev/null
menu="[...document.querySelectorAll('[role=menuitem]')]"
expect "点开那一行：写着手上是哪个文件，下面一项「取消添加」" \
  "document.body.textContent.includes('正在添加「旅行 vlog.mov」') && $menu.some((one) => one.textContent === '取消添加')"
ab eval "$menu.find((one) => one.textContent === '取消添加').click()" >/dev/null
expect "点「取消添加」：叫外框停下" "window.__fakeShell.sent.some((one) => one.type === 'cancelAdding')"
live_say "{ type: 'added', added: [], existed: [], failed: [], unsupported: [], hints: [], cancelled: true, accepts: ['视频'] }"
expect "停下了：那一行没了，说「已取消添加」" "!$S.\$('[data-task=adding]') && $live_toast.includes('已取消添加')"
ab eval "window.__live = new DataTransfer(); window.__live.items.add(new File(['a'], '周末爬山.mp4', { type: 'video/mp4' }))" >/dev/null
live_fire dragenter
live_fire drop
expect "正式版松手一个视频：跳到「视频」打开它、说已添加；详情里有「文字稿」那一段（没设识别服务的说先去设置），不挂下载、删除那几项（原件就这一份）" \
  "$S.\$('.vd-title')?.textContent === '周末爬山' && document.querySelector('.video-detail .vt-body')?.dataset.transcript === 'unset'"\
" && !document.querySelector('.video-detail').dataset.state && $live_toast.includes('已添加「周末爬山.mp4」')"
ab eval "window.__live = new DataTransfer(); window.__live.items.add(new File(['a'], '老录像.avi', { type: 'video/x-msvideo' }))" >/dev/null
live_fire dragenter
live_fire drop
lost="document.querySelector('.vd-lost')"
expect "苹果系统放不了的格式：播放区写明、下面「用默认程序打开」，一样有「文字稿」那一段" \
  "$S.\$('.vd-title')?.textContent === '老录像' && $lost?.textContent.includes('系统不支持播放此格式')"\
" && $lost.querySelector('button')?.textContent === '用默认程序打开' && !!document.querySelector('.video-detail .vt-body')"
ab eval "document.querySelector('.vd-lost button').click()" >/dev/null
expect "点「用默认程序打开」：只给编号叫外框开" \
  "window.__fakeShell.sent.some((one) => one.type === 'reveal' && one.what === 'original' && one.item > 0 && !('path' in one))"
# 能放的视频：卡片上有封面。$1 是检查里那段真视频、$2 是拖进来的文件名
live_clip() {
  ab eval "fetch(new URL('../pages/$1', location.href)).then((r) => r.arrayBuffer()).then((bytes) => {
    window.__live = new DataTransfer(); window.__live.items.add(new File([bytes], '$2', { type: 'video/webm' })); })" >/dev/null
  live_fire dragenter
  live_fire drop
}
# 标题是 $1 的那张卡片的封面：原图宽、怎么放
cover_of() {
  print -r -- "(() => { const card = [...document.querySelectorAll('.list-pane .video-card')]"\
".find((one) => one.querySelector('.card-title')?.textContent === '$1'); const img = card?.querySelector('.card-img img');"\
" return img ? img.naturalWidth + ' ' + getComputedStyle(img).objectFit : '没有封面'; })()"
}
live_clip clip.webm 横拍.webm
expect "拖进一个横拍视频：卡片出封面，裁满那一格（防：一直是空底）" "$(cover_of 横拍) === '320 cover'"
# clip-tall.webm 是 ffmpeg 做的一小段纯色（180×320，没有真内容）
live_clip clip-tall.webm 竖拍.webm
expect "竖拍的封面整幅露出（防：16:9 一裁只剩中间一小截）" "$(cover_of 竖拍) === '180 contain'"
no_page_errors "视频和文件页"

# —— 开着「每存一条，自己读一遍」：拖进来的文件十分钟后才读，这之前来得及说不给看
open_shell "?sources=all&live&kbstudy=1"
ab eval "window.__live = new DataTransfer(); \
  window.__live.items.add(new File(['%PDF-1.4'], '朝北那套两室一厅的租房合同补充说明和物品清单.pdf', { type: 'application/pdf' }))" >/dev/null
live_fire dragenter
live_fire drop
live_acts="[...([...document.querySelectorAll('.toast')].at(-1)?.querySelectorAll('.toast-action') ?? [])]"
expect "开着自动读：说「10 分钟后读进知识树」，旁边一颗「不给其他 AI 看」（防：私人的文件悄悄读了）" \
  "$live_toast.includes('已添加，10 分钟后读进知识树') && $live_acts.map((one) => one.textContent).join() === '不给其他 AI 看'"
check "这一句写得全（防：文件名一长，什么时候读那半句被省略号吃掉）" \
  "(() => { const said = [...document.querySelectorAll('.toast-message')].at(-1); return said.scrollWidth <= said.clientWidth; })()"
ab screenshot "$HIMIND_WEB_SHOTS/拖进文件-自动读.png" >/dev/null 2>&1
ab eval "${live_acts}[0].click()" >/dev/null
expect "点了：这份标成不给看，说一声也不读进知识树（防：以为只挡别的 AI）" \
  "$live_toast.includes('其他 AI 将无法查阅此内容，也不会读进知识树') && window.__fakeShell.items.some((one) => one.withheld && one.source === 'file')"
no_page_errors "拖进来的文件：开着自动读"

# —— 窗口比后台早起来一步（装好新版后头一回打开、开机）：一打开就问的「现在能收哪几种」没连上，后台起来了也没再问，拖什么都没反应（2026-12-22 用户遇到）
open_shell "?sources=all&agent=late"
ab eval "window.__live = new DataTransfer(); window.__live.items.add(new File(['%PDF'], '合同.pdf', { type: 'application/pdf' })); true" >/dev/null
expect "后台晚一步起来：列表照样出来" "document.querySelectorAll('.item-row').length > 0"
live_fire dragenter
expect "后台晚一步起来：从访达拖文件进窗口照样蒙一层（防：没问到能收哪几种，从此拖什么都没反应）" \
  "document.querySelector('.drop-veil')?.hasAttribute('data-on') === true && document.querySelector('.drop-note').textContent.includes('PDF')"
no_page_errors "后台晚一步起来"
fi
