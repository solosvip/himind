# 网页检查：详情里点右键（待定第 48 张；browserCheck.sh 拼进来跑，接在 videoDownload.sh 后面，用 imageViewer.sh 的 $P、videoDownload.sh 的 $V 和 $S）。
# 没选中字的地方出这一条的菜单（和右上角「更多」同一个）；图上最前面多「看大图」「导出图片 ▸ WebP / PNG」，视频上多「下载视频 ▸ 各档」「导出视频 ▸ 各档」（导出在 exportVideo.sh 查，删除已下载的在 viewerFiles.sh 查）；
# 链接上、选中的字上照旧是系统的（右键事件不拦、不出 himind 的菜单）。macOS 右键时浏览器先选上点到的那个词再出菜单，这里也照样模拟。
# 每个 ✓ 后面写着它防什么问题。
ab eval "$(cat <<'JS'
window.__dm = (() => {
  const S = window.__shell, P = window.__qv;
  const detail = () => P.detail();
  const menus = () => S.$$('.menu:not([data-leaving])');
  // 菜单里的一项项，分隔线写成「—」
  const names = (menu) => [...(menu?.querySelectorAll('.menu-item .menu-name, .menu-sep') ?? [])].map((one) => (one.classList.contains('menu-sep') ? '—' : one.textContent));
  const top = () => names(menus()[0]);
  const sub = () => names(menus()[1]);
  const pick = (label, level = 0) => [...(menus()[level]?.querySelectorAll('.menu-item') ?? [])].find((one) => one.querySelector('.menu-name')?.textContent === label)?.click();
  const esc = () => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }));
  const text = () => detail()?.querySelector('.tweet-detail-text');
  const link = () => text()?.querySelector('a[href]');
  const image = () => P.zooms()[0];
  const video = () => detail()?.querySelector('.player-video');
  // 正文第一段字里从第 from 个字起选 n 个
  const select = (from = 0, n = 4) => {
    const walker = document.createTreeWalker(text(), NodeFilter.SHOW_TEXT);
    let node = walker.nextNode();
    while (node && node.textContent.trim().length < from + n) node = walker.nextNode();
    const range = document.createRange();
    range.setStart(node, from); range.setEnd(node, from + n);
    getSelection().removeAllRanges(); getSelection().addRange(range);
    return range.getBoundingClientRect();
  };
  const selected = () => getSelection().toString();
  // 在 el 上点右键：先按下右键（webkit 为真时：再像 macOS 那样把点到的词选上），再出菜单；点在 x、y（窗口里的位置，不写是 el 正中）。
  // 返回出菜单那一下拦没拦（true：拦了、出 himind 的菜单；false：照旧出系统的）
  const right = (el, x, y, webkit = false) => {
    const r = el.getBoundingClientRect();
    const at = { bubbles: true, cancelable: true, button: 2, clientX: x ?? r.left + r.width / 2, clientY: y ?? r.top + r.height / 2 };
    el.dispatchEvent(new MouseEvent('mousedown', at));
    if (webkit) select();
    return !el.dispatchEvent(new MouseEvent('contextmenu', at));
  };
  return { detail, menus, top, sub, pick, esc, text, link, image, video, select, selected, right };
})();
JS
)" >/dev/null
D=window.__dm

ab eval "(() => { const f = window.__fakeShell;
  const id = f.add({ authorHandle: 'menu_fan', lead: '图、视频、链接各一个', wire: { published_at: '2026-10-22T08:00:00.000Z' } });
  const it = f.items.find((one) => one.id === id);
  f.setDetail(id, { id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/@menu_fan/内容.md',
    root: { id: '1', url: it.url, author_handle: it.author_handle, author_name: it.author_name, text: '先看这一段字，再点 https://example.com/a 这个链接', published_at: '2026-10-22T08:00:00.000Z', quote: [], media: [
      { kind: 'image', width: 1600, height: 900, src: $P.pic(1600, 900, '#5b7fa6'), state: 'done', link: null },
      { kind: 'video', width: 1280, height: 720, src: $P.pic(1280, 720, '#a65b7f'), state: 'done', link: 'https://x.com/menu_fan/status/1/video/1',
        video: { file: '2.mp4', state: 'remote', lines: 720, src: $V.webm, qualities: $V.qualities } } ] },
    thread: [], comments: [] });
  window.__dmId = id; return true; })()" >/dev/null
ab eval "$P.openRow(window.__dmId); true" >/dev/null
expect "打开那一条：正文、链接、一张图、一个视频都画出来了（检查自己的准备）" "!!$D.text() && !!$D.link() && !!$D.image() && !!$D.video()"
expect "开了 0.7 秒算读过（检查自己的准备：不然「更多」写「标为已读」，过一会儿右键写「标为未读」，两个菜单对不上）" "window.__fakeShell.items.find((one) => one.id === window.__dmId).read === true"

# —— 空白处：和右上角「更多」一模一样
ab eval "$S.\$\$('.detail-pane .detail-body:not(.detail-ghost) .tb-right .cap-button').find((one) => one.getAttribute('aria-label') === '更多').click(); true" >/dev/null
expect "「更多」开着（检查自己的准备）" "$D.top().includes('复制路径给 AI')"
ab eval "window.__dmMore = JSON.stringify($D.top()); $D.esc(); true" >/dev/null
expect "「更多」关掉了（检查自己的准备）" "$D.menus().length === 0"
check "在详情空白处点右键：拦下系统的菜单（防：出的是系统的查询、拷贝、共享，和列表里的右键不一样）" "$D.right($D.detail(), $D.detail().getBoundingClientRect().left + 4, $D.detail().getBoundingClientRect().top + 4)"
expect "出的是这一条的菜单，和右上角「更多」一模一样，没有看大图那几项（防：两处菜单不一样，找一样操作要记两套）" "JSON.stringify($D.top()) === window.__dmMore && $D.top()[0] === '打开' && !$D.top().includes('查看大图')"
ab eval "$D.esc(); true" >/dev/null
expect "Esc 关掉菜单" "$D.menus().length === 0"

# —— 图上：最前面看大图、导出图片（这张图没写文件名，认不出是资料库里哪个文件，没有下载、删除）
check "在图上点右键：出 himind 的菜单" "$D.right($D.image())"
expect "图上：最前面「看大图」「导出图片」，隔一条线，后面是这一条的菜单（防：图上只能出系统的拷贝图像，导不了原尺寸）" \
  "JSON.stringify($D.top()) === JSON.stringify(['查看大图', '导出图片', '—', ...JSON.parse(window.__dmMore)])"
ab eval "$D.pick('导出图片'); true" >/dev/null
expect "「导出图片」下一级：WebP、PNG（和看大图里那颗按钮一样）" "JSON.stringify($D.sub()) === JSON.stringify(['WebP', 'PNG'])"
ab eval "window.__dmSaved = window.__fakeShell.saves.saved.length; $D.pick('PNG', 1); true" >/dev/null
expect "挑 PNG：叫外框导出原图，名字是「@账号 发布日期」.png，提示条带「在访达中显示」（防：右键导的和看大图里导的不是一样的东西）" \
  "window.__fakeShell.saves.saved.length === window.__dmSaved + 1 && \
  window.__fakeShell.saves.saved.at(-1) === '/Users/me/Downloads/@menu_fan 2026-10-22.png' && $P.last() === '已导出到「下载」：@menu_fan 2026-10-22.png' && \
  !!$P.toastAction('在访达中显示')"
check "又在图上点右键（检查自己的准备）" "$D.right($D.image())"
expect "菜单开着（检查自己的准备）" "$D.top()[0] === '查看大图'"
ab eval "$D.pick('查看大图'); true" >/dev/null
expect "挑「看大图」：打开看大图，是这一张（防：菜单里的看大图打不开，或者打开的是别的）" "!!$P.qv() && $P.img()?.naturalWidth === 1600"
ab eval "$P.key('Escape'); true" >/dev/null
expect "Esc 关掉看大图" "!$S.\$('.qv')"

# —— 视频上：最前面下载视频 ▸ 各档、导出视频 ▸ 各档
check "在视频上点右键：出 himind 的菜单（防：出的是系统的视频菜单，找不到下载）" "$D.right($D.video())"
expect "视频上：最前面「下载视频」「导出视频」，隔一条线，后面是这一条的菜单" \
  "JSON.stringify($D.top()) === JSON.stringify(['下载视频', '导出视频', '—', ...JSON.parse(window.__dmMore)])"
ab eval "$D.pick('下载视频'); true" >/dev/null
expect "「下载视频」下一级：各档，和视频右上角的下载按钮一样" "JSON.stringify($D.sub()) === JSON.stringify(['360p', '720p', '1080p'])"
ab eval "window.__dmAsked = window.__fakeShell.video.asked.length; $D.pick('1080p', 1); true" >/dev/null
expect "挑 1080p：叫后台另下这一档（防：右键里挑了没下）" "window.__fakeShell.video.asked.length === window.__dmAsked + 1 && JSON.stringify(window.__fakeShell.video.asked.at(-1)) === JSON.stringify({ id: window.__dmId, file: '2.mp4', lines: 1080 })"

# —— 链接上、选中的字上：照旧是系统的
expect "菜单都关了（检查自己的准备）" "$D.menus().length === 0"
check "在链接上点右键：不拦，照旧出系统的打开链接、拷贝链接（防：链接拷不了）" "!$D.right($D.link()) && $D.menus().length === 0"
ab eval "window.__dmBox = $D.select(); window.__dmText = $D.selected(); true" >/dev/null
check "在选中的字上点右键：不拦，照旧出系统的拷贝、查询（防：选了字右键拷不了）" "window.__dmText.length === 4 && !$D.right($D.text(), window.__dmBox.left + window.__dmBox.width / 2, window.__dmBox.top + window.__dmBox.height / 2) && $D.menus().length === 0 && $D.selected() === window.__dmText"
check "选着字、在空白处点右键：出这一条的菜单，选中的字还在（防：选过一段字以后整个详情都只出系统的）" "$D.right($D.detail(), $D.detail().getBoundingClientRect().left + 4, $D.detail().getBoundingClientRect().top + 4) && $D.selected() === window.__dmText"
expect "菜单开着" "$D.top()[0] === '打开'"
ab eval "$D.esc(); getSelection().removeAllRanges(); true" >/dev/null
expect "菜单关了（检查自己的准备）" "$D.menus().length === 0"
check "没选字时在字上点右键（macOS 会先把那个词选上）：出这一条的菜单，那个词不留着选中（防：照出菜单那一刻判，点在哪个字上都出系统的；菜单开着后面一个词灰着）" "$D.right($D.text(), undefined, undefined, true) && $D.selected() === ''"
expect "菜单开着" "$D.top()[0] === '打开'"
ab eval "$D.esc(); true" >/dev/null
expect "菜单关了" "$D.menus().length === 0"
no_page_errors "详情里的右键"
