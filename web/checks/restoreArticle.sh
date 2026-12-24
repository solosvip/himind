# 网页检查：公众号原版里「从备份恢复」（browserCheck.sh 拼进来跑，待定第 154 张，照用户选的小样「每张图上一颗」；假后台见 fakeDetailBackup.ts、fakeTidy.ts，
# 假原版 checks/pages/original.html 和窗口同源、看得到框里面）。真的情况有两种，这里照样摆出来：本机文件丢了（原版里写着「图片/」，打开是 404），
# 在 himind 里删了已下载的、原网站也没了（原版里改回了原地址，打不开）。
# 看：只在备份里、打不开的图照原图的比例占好位置、看不见，窗口在那一块上盖替换图：大图写「本机文件已丢失」、下面一颗「从备份恢复」，
# 放不下字的小图标只铺一块浅灰；打得开的不盖；盖得一像素不差，窗口变窄跟着挪；占位的那张不进看大图；点了在恢复，
# 取回来换成本机那张、载入了才拿掉替换图，下面的字不跳，还是打不开的照旧占着；备份硬盘没连上写等哪一个，连上以后自己接着。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__ra = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  // 只认正在用的那个框（换篇时旧的那份在影子里淡出，见 originalPage.sh）
  const body = () => S.$('.detail-pane .detail-body:not(.detail-ghost)');
  const frame = () => body()?.querySelector('.original-page') ?? null;
  const doc = () => frame()?.contentDocument ?? null;
  const ready = () => !!frame()?.hasAttribute('data-sized') && doc()?.readyState === 'complete';
  const opened = () => Number(S.$('.list-pane [data-row=article][data-selected]')?.dataset.itemId ?? 0);
  // 假原版里依次是大图、小图标、细分隔线、带链接的大图、第二张大图（图片/1、3、4、1、2.webp）
  const img = (n) => doc()?.querySelectorAll('#js_content img')[n] ?? null;
  const BIG = 4, ICON = 1, LINE = 2;
  const held = () => [...(doc()?.querySelectorAll('#js_content img[data-himind-lost]') ?? [])].map((one) => one.dataset.himindName);
  const hidden = (n) => doc().defaultView.getComputedStyle(img(n)).visibility === 'hidden';
  const loaded = (n) => img(n).complete && img(n).naturalWidth > 0;
  // 原版里一张图打不开：本机文件丢了（「图片/」里没有，404）；原网站也没了（原地址，原版的规定不许连，一样打不开）
  const NOWHERE = 'http://127.0.0.1:9/mmbiz/2.jpg';
  const breakLocal = (n, name = '丢了.webp') => img(n).setAttribute('src', '图片/' + name);
  const breakRemote = (n) => img(n).setAttribute('src', NOWHERE);
  const tiles = () => [...(body()?.querySelectorAll('.original-lost-image') ?? [])];
  const lost = (tile) => tile?.querySelector('.picture-lost') ?? null;
  const label = (tile) => lost(tile)?.querySelector('[role=img]')?.textContent ?? '';
  const buttons = (tile) => [...(lost(tile)?.querySelectorAll('button') ?? [])].map((one) => one.textContent.trim());
  const button = (tile, text) => [...(lost(tile)?.querySelectorAll('button') ?? [])].find((one) => one.textContent.trim() === text);
  const note = (tile) => lost(tile)?.querySelector('.restore-note')?.textContent ?? '';
  // 替换图和框里占位的那张一样大、一样位置（框不滚，框里看得见的位置加上框在窗口里的位置）
  const covers = (tile, n) => {
    const t = tile.getBoundingClientRect(), f = frame().getBoundingClientRect(), i = img(n).getBoundingClientRect();
    const ok = [t.left - (f.left + i.left), t.top - (f.top + i.top), t.width - i.width, t.height - i.height].every((d) => Math.abs(d) <= 0.5);
    return ok || JSON.stringify({ tile: [t.left, t.top, t.width, t.height], frame: [f.left, f.top], img: [i.left, i.top, i.width, i.height] });
  };
  // 字、下面那一行在替换图里水平居中，两行一起上下居中，隔 --sp-12；一行里的几样上下居中（同 restoreDetail.sh）
  const mid = (r) => (r.left + r.right) / 2, middle = (r) => (r.top + r.bottom) / 2;
  const centered = (tile) => {
    const box = lost(tile), b = box.getBoundingClientRect(), gap = parseFloat(getComputedStyle(box).rowGap);
    const rows = [...box.children].map((one) => one.getBoundingClientRect());
    const inside = [...box.querySelectorAll('.restore-actions, .restore-note')]
      .map((row) => [...row.children].map((one) => middle(one.getBoundingClientRect())));
    const ok = rows.length >= 2 && gap === S.px('--sp-12') && rows.every((r) => Math.abs(mid(r) - mid(b)) < 0.5)
      && Math.abs((rows[0].top + rows.at(-1).bottom) / 2 - middle(b)) < 0.5 && rows.slice(1).every((r, k) => Math.abs(r.top - rows[k].bottom - gap) < 0.5)
      && inside.every((row) => row.every((y) => Math.abs(y - row[0]) < 0.5));
    return ok || JSON.stringify({ gap, box: [b.left, b.top, b.width, b.height], rows: rows.map((r) => [r.left, r.top, r.width, r.height]) });
  };
  // 点按钮正中，点到的就是它（不是底下的框）
  const reachable = (tile) => [...lost(tile).querySelectorAll('button')].every((one) => {
    one.scrollIntoView({ block: 'center' });
    const r = one.getBoundingClientRect();
    return one.contains(document.elementFromPoint(mid(r), middle(r)));
  });
  const decided = () => F().backup.tidy.sent.filter((one) => one.path.endsWith('/decide'));
  // 摆：第二张大图删了已下载的、原网站也没了（原地址），小图标本机文件丢了，细分隔线只在备份里、可是打得开
  // 细分隔线后面再让它打不开（换成「图片」里没有的那个名字）
  const put = (id) => F().detailBackup(id,
    { images: ['2.webp', '丢了.webp', '4.webp', '丢了-线.webp'], links: { '2.webp': NOWHERE }, kind: 'only', places: ['t7'] });
  return { frame, doc, ready, opened, img, BIG, ICON, LINE, held, hidden, loaded, breakLocal, breakRemote,
    tiles, lost, label, buttons, button, note, covers, centered, reachable, decided, put };
})();
JS
)" >/dev/null
R=window.__ra
B="window.__fakeShell.backup"
D="window.__fakeShell.backup.tidy"
ab eval "const at = new Date(Date.now() - 3600e3).toISOString(); Object.assign($B, { password: true, destinations: [
  { id: 't7', kind: 'folder', name: 'Samsung T7', location: '/Volumes/T7/himind备份', reachable: true, last_at: at, last_ok_at: at, last_result: 'ok' }
] }); true" >/dev/null
expect "侧栏里公众号那一行出来了（来源等计数回来才列全）" "!!document.querySelector('.sb-nav [data-source=\"wechat\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"wechat\"]').click()" >/dev/null
expect "点开公众号：第一篇的原版载入了，图都在（检查自己的准备）" \
  "$R.ready() && [...$R.doc().querySelectorAll('#js_content img')].every((one) => one.complete && one.naturalWidth > 0)"
check "都在本机：原版里不占位、不盖替换图（防：没丢的图也被盖住）" "$R.held().length === 0 && $R.tiles().length === 0"
ab eval "window.__raBig = $R.img($R.BIG).getBoundingClientRect().height; window.__raPage = $R.doc().body.scrollHeight;
  window.__raOne = $R.opened(); $R.breakRemote($R.BIG); true" >/dev/null
expect "第二张大图打不开了（检查自己的准备）" "$R.img($R.BIG).complete && $R.img($R.BIG).naturalWidth === 0"
ab eval "$R.put(window.__raOne); true" >/dev/null
expect "后台说这几张只在备份里：原网站也没了的那张占位、看不见（防：只露一个破图标，没处点）" "$R.held().join() === '2.webp' && $R.hidden($R.BIG)"
ab eval "$R.breakLocal($R.ICON); true" >/dev/null
expect "这时小图标的本机文件也打不开了：跟着占位（防：先知道名单、后打不开的不占）" \
  "$R.held().join() === '丢了.webp,2.webp' && $R.hidden($R.ICON) && $R.tiles().length === 2"
check "只在备份里可是打得开的（细分隔线）：照常显示，不盖替换图（防：原网站还在的图也被盖住）" "!$R.hidden($R.LINE) && $R.loaded($R.LINE)"
check "占位照原图的比例，和图在时一样高、整篇一样长，一行里的小图标也不矮（防：占成一条线或一大块，取回来时下面的字整块跳）" \
  "Math.abs($R.img($R.BIG).getBoundingClientRect().height - window.__raBig) <= 0.5 && $R.doc().body.scrollHeight === window.__raPage"
# 细分隔线先照现在的高写死（版面不动），再让它打不开：整篇一样高，框不会再报一回高度，只能靠盯着这张图打不开
ab eval "$R.img($R.LINE).style.height = $R.img($R.LINE).getBoundingClientRect().height + 'px'; true" >/dev/null
check "细分隔线写死了高，整篇一样长（检查自己的准备）" "$R.doc().body.scrollHeight === window.__raPage"
ab eval "$R.breakLocal($R.LINE, '丢了-线.webp'); true" >/dev/null
expect "大小写死的细分隔线打不开了：整篇一样高，照样占位（防：只在框报新高度时顺带占位，写死大小的图打不开了不占）" \
  "$R.held().join() === '丢了.webp,丢了-线.webp,2.webp' && $R.tiles().length === 3 && $R.doc().body.scrollHeight === window.__raPage"
check "大图：替换图写「本机文件已丢失」，下面一颗「从备份恢复」" "$R.label($R.tiles()[2]) === '本机文件已丢失' && $R.buttons($R.tiles()[2]).join() === '从备份恢复'"
# 三块刚盖上，等摆好再量（待定 169：CI 里当场量偶发没过，只印了 false）；没成立时印出各块的宽、底色、有没有字
expect "小图标、细分隔线放不下字：只铺一块浅灰，和大图那块同一种底，不写字、没有按钮（防：字挤出一小块、按钮比图还大）" \
  "(() => { const t = $R.tiles(), bg = (n) => getComputedStyle(t[n]).backgroundColor;
    return (!$R.lost(t[0]) && !$R.lost(t[1]) && t[0].getBoundingClientRect().width === 32 && [0, 1].every((n) => bg(n) === bg(2)))
      || JSON.stringify(t.map((one, n) => ({ 宽: one.getBoundingClientRect().width, 底: bg(n), 有字: !!$R.lost(one) }))); })()"
for width in 1440 1180; do
  ab set viewport $width 900 >/dev/null
  expect "$width 宽：三块替换图和原版里占位的那三张一像素不差（防：框变窄、前面的图下好了往下挪，替换图留在原处）" \
    "$R.tiles().length === 3 && [$R.ICON, $R.LINE, $R.BIG].every((n, k) => $R.covers($R.tiles()[k], n) === true)"
  expect "$width 宽：字和按钮在替换图里水平居中、两行一起上下居中、隔一档间距" "$R.centered($R.tiles()[2]) === true"
done
ab set viewport 1440 900 >/dev/null
check "按钮点得到（防：盖在框上点不到，点了落到原版里）" "$R.reachable($R.tiles()[2])"
ab eval "$R.img(0).click(); true" >/dev/null
expect "点原版里的另一张大图：看大图里只有打得开的那一张（一张不出计数），占位的那张不在里面（防：翻到一张打不开的）" \
  "!!$S.\$('.qv-dim') && !$S.\$('.qv-count') && $S.\$\$('.qv-img').length === 1 && !!$S.\$('.qv-img')?.getAttribute('src')?.endsWith('/1.webp')"
ab press Escape >/dev/null
expect "Esc 关掉看大图" "!$S.\$('.qv-dim')"

# —— 点了：在恢复，只发一回；取回来换成本机那张，载入了才拿掉替换图
ab eval "$B.hold('restore'); $R.button($R.tiles()[2], '从备份恢复').click(); true" >/dev/null
expect "点了：写「正在恢复」" "$R.buttons($R.tiles()[2])[0] === '正在恢复'"
ab eval "$R.button($R.tiles()[2], '正在恢复').click(); true" >/dev/null
check "照整理备份的记法只发一回，在恢复时再点不算：这一篇的文件夹定成恢复（防：重复发）" \
  "$R.decided().length === 1 && $R.decided()[0].body.decisions.length === 1
    && $R.decided()[0].body.decisions[0].kind === 'only' && $R.decided()[0].body.decisions[0].choice === 'restore'"
ab eval "window.__raTouched = []; for (const n of [$R.ICON, $R.LINE])
  new MutationObserver((all) => window.__raTouched.push(...all.map((one) => n + ' ' + one.attributeName)))
    .observe($R.img(n), { attributeFilter: ['src', 'style'] });
  $B.release('restore'); true" >/dev/null
expect "取回来了：大图换成本机那张、照原样显示，它上面的替换图没了（防：还要原网站那个打不开的地址，或者要关掉详情再打开才看得到）" \
  "$R.held().join() === '丢了.webp,丢了-线.webp' && !$R.hidden($R.BIG) && $R.loaded($R.BIG) && $R.img($R.BIG).getAttribute('src') === '图片/2.webp'
    && $R.tiles().length === 2"
check "还是打不开的那两张从头到尾没动过（防：重试时变成打不开的图，和占位的不一样高，下面的字上下跳一下；待定 237）" \
  "window.__raTouched.length === 0 || window.__raTouched.join()"
check "取回来时下面的字不跳：那张和整篇一样高（防：占位和图不一样大，看着整块往下挤）" \
  "Math.abs($R.img($R.BIG).getBoundingClientRect().height - window.__raBig) <= 0.5 && $R.doc().body.scrollHeight === window.__raPage
    || JSON.stringify({ 图高: $R.img($R.BIG).getBoundingClientRect().height, 原来图高: window.__raBig, 整篇: $R.doc().body.scrollHeight, 原来整篇: window.__raPage })"
check "取回来了还是打不开的（小图标、细分隔线）：照旧占位、只留一块底，不写字、没有按钮（防：露出破图标，或者按钮还在、点了也取不回）" \
  "[$R.ICON, $R.LINE].every((n, k) => $R.hidden(n) && !$R.lost($R.tiles()[k]) && $R.covers($R.tiles()[k], n) === true)"

# —— 备份硬盘没连上：写等哪一个，连上以后自己接着
ab eval "$B.destinations[0].reachable = false; $S.\$\$('.list-pane [data-row=article]')[1].click(); true" >/dev/null
expect "换到第二篇，图都在（检查自己的准备）" "$R.opened() !== window.__raOne && $R.ready() && $R.loaded($R.BIG)"
ab eval "$R.breakRemote($R.BIG); $R.put($R.opened()); true" >/dev/null
expect "第二篇的大图打不开：上面「从备份恢复」" "$R.tiles().length === 1 && $R.buttons($R.tiles()[0]).join() === '从备份恢复'"
ab eval "$R.button($R.tiles()[0], '从备份恢复').click(); true" >/dev/null
expect "硬盘没连上：写「连接「Samsung T7」后自动恢复」，不再有按钮（防：一直转圈，用户不知道在等什么）" \
  "$R.note($R.tiles()[0]) === '连接「Samsung T7」后自动恢复' && $R.buttons($R.tiles()[0]).length === 0"
expect "等着的那一行和字一起居中，小钟和字上下对齐" "$R.centered($R.tiles()[0]) === true"
ab eval "$B.destinations[0].reachable = true; $D.kick(); true" >/dev/null
expect "连上了：自己接着取回来，图显示出来、替换图没了" "$R.tiles().length === 0 && $R.held().length === 0 && $R.loaded($R.BIG)"
no_page_errors "公众号原版里从备份恢复"
