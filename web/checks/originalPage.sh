# 网页检查：公众号原版（公众号这条线第 03 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 公众号点开是存下来的原版，放在详情里的一个框里（original-page 模块）。检查里每篇都指向同一份假原版（checks/pages/original.html），
# 和窗口同源、看得到框里面；正式版的框是另一个来源，框里那一段（page-frame.js）由外框放进去，这里假原版自己引。
# 看：框横跨 detail-page-w、和原版一样高（框里不滚，详情整个滚），原版变矮框跟着缩；视频小部件写死的宽比正文宽时等比缩小，
# 框变窄、样式后到时重算；点小部件交给外框在浏览器打开原文；点正文里的大图看大图（小图标、分隔线、带链接的不算）；
# 焦点在框里时 J、↑、⌘C、← →、Esc 照样灵（选着字的 ⌘C 照旧拷字），按键换了一篇焦点回到窗口。窗口宽窄（第 22 张，2026-12-16 用户定像推文）：
# 列表 648 不动、详情吃掉剩下的，原版停在正中；窄了先让掉详情多出来的，再缩列表保住原版、再收侧栏、最后才缩原版。
# 分隔线照样能拖（2026-12-09 用户定）：拖的是列表多宽，拖窄了原版照新的宽排，拖宽了原版在中间、工具栏跟着原版的边，
# 窗口变宽时列表照拖的、详情跟着宽，↩ 回到列表 648。
# 原版下面是详情下面那一块 himind 信息（2026-12-10 用户定所有来源都一样）：和正文那一栏左右对齐，拖宽拖窄跟着走。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__op = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  // 换篇时旧的那份拷一份盖在原处淡出（useDetailMotion 的 detail-ghost），里面的框会重新载入、也有那一小段：只认正在用的那个框，
  // 不然机器慢时正好在那 0.2 秒里去点、去按，落到要拿掉的影子里（2026-12-06 #415 的 CI 撞到过两回）
  const frame = () => S.$('.detail-pane .detail-body:not(.detail-ghost) .original-page');
  const doc = () => frame()?.contentDocument ?? null;
  const ready = () => !!frame()?.hasAttribute('data-sized') && doc()?.readyState === 'complete';
  const widget = () => doc()?.querySelector('[data-himind-width]') ?? null;
  // 原版的内容到哪为止、小部件外面那一层除去左右留白有多宽（frame.ts 照它算缩多少）
  const bottom = () => doc().querySelector('.rich_media_area_primary_inner').getBoundingClientRect().bottom;
  const room = () => {
    const p = widget().parentElement, s = getComputedStyle(p);
    return p.clientWidth - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight);
  };
  const zoom = () => Number(widget()?.style.zoom || 1);
  const fits = () => zoom() < 1 && Math.abs(widget().getBoundingClientRect().width - room()) <= 1;
  const opened = () => Number(S.$('.list-pane [data-row=article][data-selected]')?.dataset.itemId ?? 0);
  const item = (id) => F().items.find((one) => one.id === id);
  const sent = (type) => F().sent.filter((m) => m.type === type).at(-1) ?? null;
  const win = () => S.$('.win');
  const w = (selector) => Math.round(S.$(selector).getBoundingClientRect().width);
  // 列表的工具栏放得下：按钮不出列表，标题不截断
  const listBar = () => { const tb = S.$('.list-pane .tb'), t = tb.querySelector('.tb-title');
    return tb.scrollWidth <= tb.clientWidth && t.scrollWidth <= t.clientWidth + 1; };
  // 详情的工具栏两边照微信正文的边让开（原版那一栏两边各 (detail-page-w - detail-read-w) / 2）
  const detailBar = () => { const s = getComputedStyle(S.$('.detail-pane .tb')), side = (S.px('--detail-page-w') - S.px('--detail-read-w')) / 2;
    return s.paddingRight === side + 'px' && parseFloat(s.paddingLeft) >= side; };
  // 原版那一栏比原版宽时：工具栏的标题和按钮跟着原版的边，照微信正文两边各让开
  const barOnPage = () => { const tb = S.$('.detail-pane .tb'), s = getComputedStyle(tb), b = tb.getBoundingClientRect(), f = frame().getBoundingClientRect();
    const side = (S.px('--detail-page-w') - S.px('--detail-read-w')) / 2;
    return Math.abs(b.right - parseFloat(s.paddingRight) - (f.right - side)) <= 0.5 && Math.abs(b.left + parseFloat(s.paddingLeft) - (f.left + side)) <= 0.5; };
  // 最底下那一条和框里正文那一栏（#js_content）左右对齐，贴着窗口底
  const infoAligned = () => { const i = S.$('.detail-pane .detail-body:not(.detail-ghost) .info-bar')?.getBoundingClientRect();
    const f = frame().getBoundingClientRect(), t = doc().getElementById('js_content').getBoundingClientRect();
    return !!i && Math.abs(i.left - (f.left + t.left)) <= 0.5 && Math.abs(i.width - t.width) <= 0.5 && Math.abs(i.bottom - innerHeight) <= 0.5; };
  // 按键照真的一样发给焦点在的地方（看大图打开时焦点在它身上）
  const key = (k) => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: k, bubbles: true, cancelable: true }));
  return { frame, doc, ready, widget, bottom, room, zoom, fits, opened, item, sent, win, w, listBar, detailBar, barOnPage, infoAligned, key };
})();
JS
)" >/dev/null
P=window.__op
expect "侧栏里公众号那一行出来了（来源等计数回来才列全）" "!!document.querySelector('.sb-nav [data-source=\"wechat\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"wechat\"]').click()" >/dev/null
expect "点开公众号：第一篇自动打开，详情里是原版的框，不是阅读页（防：公众号还画 AI 的阅读页）" \
  "$P.ready() && !$S.\$('.detail-pane .reading') && $P.frame().title === $P.item($P.opened()).article.title"
check "框的地址是这一篇的（防：几篇共用一个框，点了别的还是上一篇）" "$P.frame().src.endsWith('?item=' + $P.opened())"
check "框横跨原版那一栏：那一栏最宽 detail-page-w，两边不另留白（防：照阅读页留边，微信的版面被挤窄）" \
  "(() => { const col = $P.frame().closest('.detail-col'), s = getComputedStyle(col); return s.maxWidth === $S.px('--detail-page-w') + 'px' \
&& s.paddingLeft === '0px' && Math.abs($P.frame().getBoundingClientRect().width - col.clientWidth) <= 1; })()"
check "1440 宽（13 寸）：侧栏、列表、详情三栏都在，列表缩到最窄、原版正好是原版那么宽（防：列表守着 648，原版被挤窄重排）" \
  "$P.win().dataset.sidebar === 'open' && $P.win().dataset.detail === 'split' && $P.w('.detail-pane') === $S.px('--detail-page-w') \
&& $P.w('.list-pane') >= $S.px('--list-page-min-w') && Math.abs($P.frame().getBoundingClientRect().width - $S.px('--detail-page-w')) <= 1"
check "列表工具栏放得下：标题不截断、按钮不出列表；详情工具栏的按钮和微信正文对齐，不贴着窗口边（防：标题挤成「全…」、按钮贴边）" "$P.listBar() && $P.detailBar()"
# —— 分隔线照样能拖（2026-12-09 用户定，和推文一样）：拖的是列表多宽、单独记，连着记下当时原版那一栏多宽
check "分隔线能拖：左右箭头，键盘停得上去，列表最窄照 list-page-min-w（防：只是一条线、拖不动）" \
  "(() => { const d = $S.\$('.divider'); return getComputedStyle(d).cursor === 'col-resize' && d.tabIndex === 0 \
&& Number(d.getAttribute('aria-valuemin')) === $S.px('--list-page-min-w') && Number(d.getAttribute('aria-valuenow')) === $P.w('.list-pane'); })()"
page_drag() { local xy; xy=$(ab eval "$S.center($S.\$('.divider'), $1)"); xy=${xy//\"/}; ab mouse move ${=xy} >/dev/null; }
ab eval "window.__opBoth = $P.w('.list-pane') + $P.w('.detail-pane')" >/dev/null
page_drag 0
ab mouse down >/dev/null
page_drag 100
expect "往右拖 100：原版那一栏窄 100、列表宽 100，框跟着变窄（防：拖了没反应）" \
  "$P.w('.detail-pane') === $S.px('--detail-page-w') - 100 && $P.w('.list-pane') + $P.w('.detail-pane') === window.__opBoth \
&& Math.abs($P.frame().getBoundingClientRect().width - $P.w('.detail-pane')) <= 1"
page_drag 2000
expect "一直往右拖：原版那一栏剩最窄 detail-min-w 就停，原版照新的宽排、视频小部件照新的宽缩（防：拖到原版排不开）" \
  "$P.w('.detail-pane') === $S.px('--detail-min-w') && Math.abs($P.frame().getBoundingClientRect().width - $P.w('.detail-pane')) <= 1 && $P.fits()"
ab mouse up >/dev/null
check "松开：不再是拖的样子" "!$P.win().hasAttribute('data-dragging')"
ab set viewport 1800 900 >/dev/null
expect "窗口拉宽：列表还是拖到的宽，多出来的给详情，像推文（防：窗口一变又弹回去，或者拉宽了详情不动、多的全给列表）" \
  "$P.win().dataset.sidebar === 'open' && $P.w('.list-pane') === window.__opBoth - $S.px('--detail-min-w') \
&& $P.w('.detail-pane') === window.__opBoth + 360 - $P.w('.list-pane')"
ab eval "$S.\$('.divider').focus()" >/dev/null
ab press Home >/dev/null
expect "按 Home：列表到最窄 list-page-min-w，原版那一栏比原版宽" "$P.w('.list-pane') === $S.px('--list-page-min-w') && $P.w('.detail-pane') > $S.px('--detail-page-w')"
# 看的是停稳以后的样子，用 expect 等它停稳：框重新居中比两栏的宽度晚一两帧，画得慢的机器上当场量会量早（云端检查第 02 张，云端上没过）；
# 停不稳就印出框多宽、两边留白各多少
expect "原版那一栏比原版宽：框还是原版那么宽、在中间，两边留白一样宽（防：原版被拉宽走样，或者贴在一边）" \
  "(() => { const f = $P.frame().getBoundingClientRect(), p = $S.\$('.detail-pane').getBoundingClientRect(); \
return Math.abs(f.width - $S.px('--detail-page-w')) <= 1 && Math.abs((f.left - p.left) - (p.right - f.right)) <= 1 \
  || JSON.stringify({ width: f.width, want: $S.px('--detail-page-w'), left: f.left - p.left, right: p.right - f.right }); })()"
check "工具栏的标题和按钮跟着原版的边走（防：按钮跑到窗口最右边，和原版对不上）" "$P.barOnPage()"
expect "原版下面那块 himind 信息也跟着原版走，还是和正文左右对齐（防：原版居中了，下面那块还贴在左边）" "$P.infoAligned()"
ab press Enter >/dev/null
expect "按 ↩（和双击一样）：列表回到 648，详情吃掉剩下的，原版还是原版那么宽、停在正中（第 22 张：拉宽像推文）" \
  "$P.w('.list-pane') === $S.px('--list-split-w') && $P.w('.detail-pane') === window.__opBoth + 360 - $S.px('--list-split-w') \
&& (() => { const f = $P.frame().getBoundingClientRect(), p = $S.\$('.detail-pane').getBoundingClientRect(); \
return Math.abs(f.width - $S.px('--detail-page-w')) <= 1 && Math.abs((f.left - p.left) - (p.right - f.right)) <= 1; })()"
ab set viewport 1440 900 >/dev/null
expect "拉回 1440：和刚打开时一样" \
  "$P.win().dataset.sidebar === 'open' && $P.w('.detail-pane') === $S.px('--detail-page-w') \
&& $P.w('.list-pane') === window.__opBoth - $S.px('--detail-page-w')"
expect "框和原版一样高，比一屏高，框里不另滚（防：原版在框里另滚一层，详情滚到底还看不全）" \
  "Math.abs($P.frame().getBoundingClientRect().height - $P.bottom()) <= 1 && $P.frame().clientHeight > innerHeight \
&& $P.doc().documentElement.scrollHeight <= $P.frame().clientHeight + 1"
expect "最底下那一条也有：分类、复制路径、在访达中显示，和正文那一栏左右对齐（防：公众号看不出在哪个分类、找不到文件）" \
  "$P.infoAligned() && ['cat', 'copy', 'reveal'].every((act) => !!$S.\$('.detail-pane .detail-body:not(.detail-ghost) .info-bar [data-act=' + act + ']'))"
ab eval "window.__opTall = $P.frame().clientHeight; [...$P.doc().querySelectorAll('#js_content p')].slice(0, 12).forEach((p) => p.remove())" >/dev/null
expect "原版变矮，框跟着缩回来（防：框只长不缩，下面空一大截）" "$P.frame().clientHeight < window.__opTall && Math.abs($P.frame().getBoundingClientRect().height - $P.bottom()) <= 1"
expect "视频小部件写死 677 宽、比正文那一栏宽：整个等比缩小到正好放下（防：撑出版面、右边被切掉）" "$P.fits()"
check "视频号卡片写死的宽在它自己的隐藏层里：也等比缩小到正好放下（防：没认出写死的宽，不缩，右边被切、高多出一截）" \
  "(() => { const w = $P.doc().querySelector('mp-common-videosnap'), card = w.shadowRoot.firstElementChild; \
return Number(w.style.zoom || 1) < 1 && Math.abs(card.getBoundingClientRect().width - $P.room()) <= 1; })()"
ab eval "window.__opZoom = $P.zoom(); $P.frame().style.width = ($P.frame().clientWidth - 120) + 'px'" >/dev/null
expect "框变窄：照新的宽度重算，缩得更小、还是正好放下（防：只在打开时算一次）" "$P.zoom() < window.__opZoom && $P.fits()"
ab eval "$P.frame().style.width = ''" >/dev/null
expect "框变回来：缩回原来那么多" "$P.zoom() === window.__opZoom && $P.fits()"
# 原版的样式表从微信那边拿，可能比框里那一段晚到：外面那一层变窄了、框的宽没变（真文章对照里撞到过：680 宽时视频照样式没到时的宽缩）
ab eval "$P.widget().parentElement.style.setProperty('padding', '0 40px')" >/dev/null
expect "样式后到、小部件外面那一层变窄（框没变）：照新的宽度重算（防：样式没到时算的一直留着）" "$P.zoom() < window.__opZoom && $P.fits()"
ab eval "$P.widget().parentElement.style.removeProperty('padding')" >/dev/null
expect "那一层变回来：缩回原来那么多" "$P.zoom() === window.__opZoom && $P.fits()"
ab eval "$P.widget().click()" >/dev/null
expect "点视频小部件：交给外框在浏览器打开这篇的原文（防：点了没反应，或者框里跳去别处）" \
  "$P.sent('open')?.url === $P.item($P.opened()).url && $P.doc().location.pathname.endsWith('/pages/original.html')"

# —— 原版里公众号自己的视频（公众号这条线第 20 张）：点了就在那一块盖上 himind 的播放器放，不去浏览器；取不到说为什么、照旧去浏览器
ab eval "$(cat <<'JS'
window.__opVideo = (() => {
  const S = window.__shell, F = () => window.__fakeShell, P = window.__op;
  const wrapper = () => P.doc().querySelector('[id^="js_mpvedio_wrapper_wxv_"]');
  const overlay = () => S.$('.detail-pane .detail-body:not(.detail-ghost) .original-video');
  const opens = () => F().sent.filter((m) => m.type === 'open').length;
  // 播放器盖住整个小部件：框在窗口里的位置加上小部件在框里的位置，差不过 1 像素
  const covers = () => {
    const o = overlay()?.getBoundingClientRect(), f = P.frame().getBoundingClientRect();
    const w = wrapper().parentElement.getBoundingClientRect();
    return !!o && [o.left - f.left - w.left, o.top - f.top - w.top, o.width - w.width, o.height - w.height].every((d) => Math.abs(d) <= 1);
  };
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  return { wrapper, overlay, opens, covers, toasts };
})();
window.__shell.sampleClip().then((src) => { window.__fakeShell.wechatVideo.src = src; window.__opClip = src; });
true
JS
)" >/dev/null
O=window.__opVideo
expect "拿到了一小段能放的视频（检查自己的准备）" "typeof window.__opClip === 'string'"
ab eval "window.__opOpens = $O.opens(); window.__fakeShell.wechatVideo.failure = '这段视频已被发布者删除'; $O.wrapper().click()" >/dev/null
expect "取不到：提示条说为什么，照原来那样在浏览器里打开原文，不留播放器（防：点了没反应、黑着一块，不知道为什么）" \
  "$O.toasts().includes('视频放不了：这段视频已被发布者删除，已在浏览器中打开原文') && $O.opens() === window.__opOpens + 1 && !$O.overlay()"
# 这回后台说了这段在资料库里叫「3.mp4」（下面播放器上的下载、删除照它）
ab eval "window.__fakeShell.wechatVideo.failure = null; window.__fakeShell.wechatVideo.file = '3.mp4'" >/dev/null
ab eval "window.__opOpens = $O.opens(); $O.wrapper().click()" >/dev/null
expect "点公众号自己的视频：问过后台是哪一篇哪一段，就在那一块盖上播放器放起来，不去浏览器（防：点了还是跳浏览器；播放器盖歪）" \
  "JSON.stringify(window.__fakeShell.wechatVideo.asked.at(-1)) === JSON.stringify({ id: $P.opened(), video: 'wxv_4800000000000000001' }) \
   && $O.covers() && $O.overlay().querySelector('video')?.src === window.__opClip && $O.overlay().querySelector('.player[data-started]') !== null \
   && $O.opens() === window.__opOpens"
ab eval "$P.doc().querySelector('#js_content p').style.setProperty('margin-top', '120px')" >/dev/null
expect "前面的东西变高、视频往下挪：播放器跟着挪（防：盖在原来的地方、挡住别的字）" "$O.covers()"
ab eval "$P.doc().querySelector('#js_content p').style.setProperty('margin-top', '0px')" >/dev/null
expect "挪回来也跟着" "$O.covers()"
ab eval "$P.frame().style.width = ($P.frame().clientWidth - 120) + 'px'" >/dev/null
expect "框变窄、原版里的视频跟着等比缩小：播放器也缩成一样大、盖得正（防：缩小以后播放器比视频大一圈，挡住下面的字）" \
  "$P.zoom() < window.__opZoom && $O.covers()"
ab eval "$P.frame().style.width = ''" >/dev/null
expect "框变回来：播放器也变回来" "$P.zoom() === window.__opZoom && $O.covers()"

# —— 播放器上的下载、导出、删除（公众号这条线第 23 张，对齐推文的视频）：后台说了这段在资料库里叫「3.mp4」、还没下
ab eval "$(cat <<'JS'
window.__opFile = (() => {
  const rows = () => [...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')];
  const names = () => rows().map((one) => one.querySelector('.menu-name')?.textContent);
  const item = (label) => rows().find((one) => one.querySelector('.menu-name')?.textContent === label);
  const more = () => window.__opVideo.overlay()?.querySelector('.player-more');
  // 最近一回叫下载、删除的（之后窗口还会问现在怎样，不看那些）
  const asked = (path) => JSON.stringify(window.__fakeShell.mediaFiles.asked.filter((one) => one.path === path).at(-1));
  const state = () => window.__opVideo.overlay()?.dataset.state;
  const right = () => { const v = window.__opVideo.overlay().querySelector('video'), r = v.getBoundingClientRect();
    v.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 20, clientY: r.top + 20 })); };
  return { names, item, more, asked, state, right };
})();
true
JS
)" >/dev/null
M=window.__opFile
expect "后台说了这段叫什么、没下：播放器认得是哪个文件（检查自己的准备）" "$M.state() === 'remote' && !!$M.more()"
ab eval "$M.more().click()" >/dev/null
expect "「⋯」里有「下载视频」「导出视频」（防：推文的视频能下能导，公众号的不能）" \
  "$M.names().includes('下载视频') && $M.names().includes('导出视频') && !$M.names().includes('删除已下载的视频')"
ab eval "window.__fakeShell.mediaFiles.held = true; $M.item('下载视频').click()" >/dev/null
expect "点「下载视频」：叫后台下这一条里的这个文件，马上写在下" \
  "$M.asked('/v1/media/download') === JSON.stringify({ path: '/v1/media/download', ids: [$P.opened()], file: '3.mp4' }) && $M.state() === 'pending'"
ab eval "$M.more().click()" >/dev/null
expect "在下：「⋯」里写「正在下载」、点不了（防：点两回排两回）" "$M.item('正在下载')?.disabled === true && !$M.names().includes('下载视频')"
ab press Escape >/dev/null
ab eval "window.__fakeShell.mediaFiles.held = false" >/dev/null
expect "下好了：后台说这一条变了，播放器跟着改成存好了（防：一直写正在下载）" "$M.state() === 'done'"
ab eval "$M.right()" >/dev/null
expect "下好的在视频上右键：菜单最前面是带图标的「导出视频」「删除已下载的视频」，后面照旧是这一条的菜单" \
  "JSON.stringify($M.names().slice(0, 2)) === JSON.stringify(['导出视频', '删除已下载的视频']) && $M.names().length > 2 \
   && ['导出视频', '删除已下载的视频'].every((label) => !!$M.item(label).querySelector('.menu-icon'))"
ab eval "$M.item('删除已下载的视频').click()" >/dev/null
expect "点「删除已下载的视频」：叫后台删这个文件，播放器改回没下" \
  "$M.asked('/v1/media/remove') === JSON.stringify({ path: '/v1/media/remove', ids: [$P.opened()], file: '3.mp4' }) && $M.state() === 'remote'"
ab eval "$M.more().click()" >/dev/null
expect "删了以后「⋯」里又是「下载视频」（防：还写着删除，点了删个空）" "$M.names().includes('下载视频') && !$M.names().includes('删除已下载的视频')"
ab eval "window.__opExports = window.__fakeShell.settings.exports.started.length; $M.item('导出视频').click()" >/dev/null
expect "点「导出视频」：照导出放哪叫后台导这一个视频，只有一档（几 p 写 0），名字照原版里的图导出时的起法（防：导成整篇、名字乱码）" \
  "(() => { const all = window.__fakeShell.settings.exports.started, one = all.at(-1);
    return all.length === window.__opExports + 1 && JSON.stringify(one.ids) === JSON.stringify([$P.opened()]) && one.format === 'video'
      && one.video.file === '3.mp4' && one.video.lines === 0 && /^(@\\S+|视频)( \\d{4}-\\d{2}-\\d{2})?( \\d+)?$/.test(one.video.name); })()"
expect "导完：右下角说导到哪、导成什么名字（防：导完不知道放哪了）" \
  "$O.toasts().includes('已导出到「下载」：' + window.__fakeShell.settings.exports.started.at(-1).video.name + '.mp4')"
ab eval "window.__fakeShell.wechatVideo.file = null" >/dev/null

# —— 点正文里的图看大图（DESIGN.md「看大图」）：假原版里依次是大图、小图标、细分隔线、带链接的大图、第二张大图
ab eval "window.__opImg = (n) => $P.doc().querySelectorAll('#js_content img')[n]" >/dev/null
expect "假原版里的图都载入了（检查自己的准备）" "[...$P.doc().querySelectorAll('#js_content img')].every((img) => img.complete && img.naturalWidth > 0)"
check "鼠标移到大图上是放大镜，小图标、带链接的不是（防：哪张能点看不出来）" "(() => { const Over = $P.doc().defaultView.PointerEvent; \
for (const n of [0, 1, 3]) window.__opImg(n).dispatchEvent(new Over('pointerover', { bubbles: true })); \
return window.__opImg(0).style.cursor === 'zoom-in' && window.__opImg(1).style.cursor !== 'zoom-in' && window.__opImg(3).style.cursor !== 'zoom-in'; })()"
ab eval "window.__opImg(0).click()" >/dev/null
expect "点第一张大图：看大图打开，从这张开始，只算两张大图（防：点了没反应，或者把小图标、分隔线、带链接的也算进去）" \
  "$S.\$('.qv-count')?.textContent.replace(/\\s/g, '') === '1/2' && !!$S.\$('.qv-img')?.getAttribute('src')?.endsWith('/1.webp')"
check "框没跳走、没交给外框打开别的（防：点图当成点链接）" "$P.doc().location.pathname.endsWith('/pages/original.html')"
ab eval "$P.key('Escape')" >/dev/null
expect "Esc 关掉看大图" "!$S.\$('.qv-dim')"
check "详情还开着这一篇（防：Esc 一下把详情也关了）" "$P.win().dataset.detail === 'split' && $P.ready()"
ab eval "window.__opImg(1).click(); window.__opImg(2).click()" >/dev/null
sleep 0.4
check "点小图标、分隔线：不弹看大图（防：装饰的小图也弹大图）" "!$S.\$('.qv-dim')"
ab eval "window.__opImg(4).click()" >/dev/null
expect "点第二张大图：从第二张开始" "$S.\$('.qv-count')?.textContent.replace(/\\s/g, '') === '2/2' && !!$S.\$('.qv-img')?.getAttribute('src')?.endsWith('/2.webp')"
ab eval "$P.key('Escape')" >/dev/null
expect "再关掉" "!$S.\$('.qv-dim') && $P.ready()"
ab eval "window.__opFirst = $P.opened(); $S.\$\$('.list-pane [data-row=article]')[1].click()" >/dev/null
expect "点第二篇：框换成第二篇的原版" "$P.opened() !== window.__opFirst && $P.ready() && $P.frame().src.endsWith('?item=' + $P.opened())"

# —— 焦点落进原版的框里（在原版里点了一下、选了字）：窗口的键照样灵。框里那一段把归窗口的键交出来，按键用真的（agent-browser 发给焦点在的框）
copies="window.__fakeShell.sent.filter((m) => m.type === 'copy').length"
focus_frame() {
  ab eval "$P.frame().contentWindow.focus(); true" >/dev/null
  expect "焦点在原版的框里（检查自己的准备）" "$P.ready() && document.activeElement === $P.frame() && $P.doc().hasFocus()"
}
focus_frame
ab eval "window.__opAt = $P.opened(); window.__opListAt = $P.w('.list-pane'); \
window.__opRows = $S.\$\$('.list-pane [data-row=article]').map((r) => Number(r.dataset.itemId)); true" >/dev/null
ab press j >/dev/null
expect "焦点在框里按 J：换到下一篇（防：在原版里点了一下，J、K、Esc 都没反应，得先点框外面）" \
  "$P.opened() === window.__opRows[window.__opRows.indexOf(window.__opAt) + 1]"
check "换了一篇，焦点回到窗口：详情每篇重新画，旧的框连同焦点一起没了（防：焦点留在新的框里，载进来之前按的键没人接，连按 J 丢几下）" \
  "document.activeElement === document.body"
focus_frame
ab press ArrowUp >/dev/null
expect "焦点在框里按 ↑（固定的键，不在键表里）：回到上一篇" "$P.opened() === window.__opAt"
focus_frame
ab eval "$P.doc().getSelection().selectAllChildren($P.doc().querySelector('#js_content p')); window.__opCopies = $copies; true" >/dev/null
ab press Meta+c >/dev/null
sleep 0.4
check "框里选着字按 ⌘C：拷贝那段字，不复制路径（防：想拷原版里的一句话，拷走的是文件路径）" "$copies === window.__opCopies"
ab eval "$P.doc().getSelection().removeAllRanges(); true" >/dev/null
ab press Meta+c >/dev/null
expect "没选字按 ⌘C：复制这一篇的路径给 AI，和焦点在窗口里一样（防：框里按 ⌘C 什么都不做）" \
  "$copies === window.__opCopies + 1 && window.__fakeShell.sent.filter((m) => m.type === 'copy').at(-1).text.includes('内容.md')"
ab eval "getSelection().selectAllChildren($S.\$('.list-pane .item-row-rest')); window.__opCopies = $copies; true" >/dev/null
focus_frame
check "窗口里选着一段字，焦点在框里（检查自己的准备）" "getSelection().toString().trim() !== '' && $P.doc().getSelection().toString() === ''"
ab press Meta+c >/dev/null
expect "窗口里先选过一段字、再点进原版按 ⌘C：还是复制路径（防：窗口里留着的旧选区挡着，按了什么都不发生）" "$copies === window.__opCopies + 1"
ab eval "getSelection().removeAllRanges(); true" >/dev/null
focus_frame
ab eval "window.__opImg(0).click(); true" >/dev/null
expect "焦点在框里点开第一张大图（检查自己的准备）" "$S.\$('.qv-count')?.textContent.replace(/\\s/g, '') === '1/2'"
ab press ArrowRight >/dev/null
expect "从原版点开的大图按 →：翻到第二张（防：← → 翻不动）" "$S.\$('.qv-count')?.textContent.replace(/\\s/g, '') === '2/2'"
ab press Escape >/dev/null
expect "按 Esc：先关看大图，焦点回到原版的框，详情还开着（防：一下把详情也关了，或者焦点丢了）" \
  "!$S.\$('.qv-dim') && $P.win().dataset.detail === 'split' && $P.ready() && document.activeElement === $P.frame() && $P.doc().hasFocus()"
ab press Escape >/dev/null
expect "再按 Esc（焦点还在框里）：关掉详情（防：焦点在框里时 Esc 没反应）" "$P.win().dataset.detail === 'none'"
ab eval "$S.\$('.list-pane [data-row=article][data-item-id=\"' + window.__opAt + '\"]').click(); true" >/dev/null
expect "再点开这一篇，等详情开好、列表回到原来那么宽（后面量窗口宽窄要它开着；防：量到打开动画的半路）" \
  "$P.win().dataset.detail === 'split' && $P.opened() === window.__opAt && $P.ready() && $P.w('.list-pane') === window.__opListAt"

# —— 窗口宽窄（DESIGN.md「布局」公众号原版那一条）
ab eval "window.__opList = $P.w('.list-pane')" >/dev/null
ab set viewport 1800 900 >/dev/null
expect "窗口拉宽：列表到 648 就不动，多出来的给详情，原版还是原版那么宽、停在正中（第 22 张像推文；防：详情不动、多的全给列表）" \
  "$P.w('.list-pane') === $S.px('--list-split-w') \
&& $P.w('.list-pane') + $P.w('.detail-pane') === window.__opList + $S.px('--detail-page-w') + 360 \
&& (() => { const f = $P.frame().getBoundingClientRect(), p = $S.\$('.detail-pane').getBoundingClientRect(); \
return Math.abs(f.width - $S.px('--detail-page-w')) <= 1 && Math.abs((f.left - p.left) - (p.right - f.right)) <= 1; })()"
ab set viewport 1360 900 >/dev/null
expect "窄到列表比最窄还窄：先收起侧栏，原版还是原版那么宽（防：先缩详情，原版重排）" \
  "$P.win().dataset.sidebar === 'closed' && $P.win().dataset.detail === 'split' && $P.w('.detail-pane') >= $S.px('--detail-page-w') \
&& Math.abs($P.frame().getBoundingClientRect().width - $S.px('--detail-page-w')) <= 1"
ab set viewport 1100 900 >/dev/null
expect "再窄：列表缩到最窄，这时才缩详情，框跟着变窄、视频小部件照新的宽缩（防：列表还宽着就先缩详情）" \
  "$P.win().dataset.detail === 'split' && $P.w('.list-pane') > $S.px('--list-page-min-w') && $P.w('.detail-pane') < $S.px('--detail-page-w') \
&& Math.abs($P.frame().getBoundingClientRect().width - $P.w('.detail-pane')) <= 1 && $P.fits()"
check "侧栏收起、列表最窄：左边让了红绿灯和「显示侧栏」，工具栏还是放得下（防：搜索按钮顶出列表、压在详情的关闭按钮上）" "$P.listBar() && $P.detailBar()"
ab set viewport 960 900 >/dev/null
expect "详情缩到最窄还放不下：一次只显示一栏" "$P.win().dataset.detail === 'overlay'"
ab set viewport 1440 900 >/dev/null
expect "拉回 1440：侧栏回来，三栏和原来一样宽" \
  "$P.win().dataset.sidebar === 'open' && $P.w('.detail-pane') === $S.px('--detail-page-w') && $P.w('.list-pane') === window.__opList"
no_page_errors "公众号原版"
