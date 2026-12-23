# 网页检查：公众号列表怎么排（browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S；2026-12-05 用户看过小样定的）。
# 设置「外观」里「公众号列表」一组二选一：列表（只有标题和摘要，不放封面）、大图（封面占满一栏，放在字下面）；两种都是文章那一行（界面整理第 05 张）；
# 点了公众号列表马上换、存进后台、本机网页留一份；存不上退回去、说为什么；后台记着的为准；别的来源不跟着变。
# 封面量的是画出来的：占满正文那一栏、照原图的比例、一条条之间不叠。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat $here/settingsHelpers.js)" >/dev/null
ab eval "$(cat <<'JS'
window.__wl = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const go = (id) => { $(`.sb-nav [data-source="${id}"]`).click(); return true; };
  const rows = () => $$('.list-pane [data-row=article]');
  const covers = () => rows().filter((one) => one.querySelector('.tw-media-cell'));
  const looks = () => $$('.settings [data-group="公众号列表"] [role=radio]');
  const on = () => looks().find((b) => b.getAttribute('aria-checked') === 'true')?.textContent ?? '';
  const pick = (name) => { looks().find((b) => b.textContent === name).click(); return true; };
  const saved = () => F().sent.filter((m) => m.type === 'request' && m.method === 'PUT' && m.path === '/v1/settings').map((m) => JSON.parse(m.body));
  const box = (el) => el.getBoundingClientRect();
  const px = (name) => parseFloat(getComputedStyle(document.body).getPropertyValue(name));
  const shown = (one) => box(one).bottom > box($('.list-pane')).top && box(one).top < box($('.list-pane')).bottom;
  // 看得见的几条：上一条的下边不压到下一条的上边（估的高和画出来的不一样时会叠）
  const stacked = () => rows().filter(shown).every((one, i, all) => i === 0 || box(all[i - 1]).bottom <= box(one).top + 0.5);
  const toast = () => $('.toast')?.textContent ?? '';
  const list = () => $('.list-pane .item-list');
  // 列表那一栏多宽：铺满列表（fill）、和推文一样宽且居中（reading）；都不是写出量到的数
  const column = () => {
    const l = box(list()), p = box(list().closest('.list-pane')), w = px('--reading-w');
    if (Math.abs(l.width - p.width) < 0.5 && p.width <= w) return 'fill';
    if (Math.abs(l.width - w) < 0.5 && Math.abs((l.left - p.left) - (p.right - l.right)) < 1) return 'reading';
    return `列表 ${l.left}～${l.right}，列表框 ${p.left}～${p.right}`;
  };
  return { go, covers, rows, looks, on, pick, saved, box, px, shown, stacked, toast, list, column };
})();
JS
)" >/dev/null
W=window.__wl
T=window.__set

# —— 没选过：不放封面
expect "侧栏里有公众号（来源名单从后台回来才画；2026-12-14 CI 上早点了一步，还没有这一行）" "!!document.querySelector('.sb-nav [data-source=wechat]')"
ab eval "$W.go('wechat')" >/dev/null
expect "没选过：公众号只有标题和摘要，不放封面（防：默认样子跟着这次改了）" "$W.rows().length > 0 && $W.covers().length === 0"
ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
expect "打开设置" "!!$T.\$('.settings')"
ab eval "$T.tab('外观').click()" >/dev/null
expect "外观里纸下面多一组「公众号列表」（防：放到别的页、找不到）" \
  "$T.title() === '外观' && JSON.stringify($T.\$\$('.settings > .set-group').map((g) => g.dataset.group)) === '[\"纸\",\"公众号列表\"]'"
check "一组两个：列表、大图，选着的是列表（防：没选过时选着大图、和列表画的对不上）" \
  "JSON.stringify($W.looks().map((b) => b.textContent)) === '[\"列表\",\"大图\"]' && $W.on() === '列表'"
check "一组单选：只有选着的那个能 Tab 到（防：Tab 要按两下才出这一组）" "JSON.stringify($W.looks().map((b) => b.tabIndex)) === '[0,-1]'"
check "和纸那一行一样排：左边「样式」和一句说明，右边两个小样图（防：两个小样图挤在块的左上角、字贴着块边）" \
  "(() => { const r = $T.row('样式'); const papers = $W.box($T.row('纸').querySelector('.set-papers')); const looks = $W.box(r?.querySelector('.set-papers')); \
  return r?.querySelector('.set-desc')?.textContent === '不放封面，或封面占满一栏' && Math.abs(looks.right - papers.right) < 0.5; })()"
check "两个小样图一样大、在一行里（防：一个高一个低）" \
  "(() => { const [a, b] = $W.looks().map((one) => $W.box(one.querySelector('i'))); \
  return a.width === b.width && a.height === b.height && a.top === b.top; })()"

# —— 选大图：马上换、存进后台、本机留一份
ab eval "$W.pick('大图')" >/dev/null
expect "点「大图」：选着的换成大图，存进后台的只有这一项（防：连带把纸、导出放哪一起写回去）" \
  "$W.on() === '大图' && JSON.stringify($W.saved().at(-1)) === '{\"wechat_look\":\"cards\"}'"
check "本机网页里留一份（下回打开后台还没回话时先照它画，不闪一下列表）" "localStorage.getItem('himind.wechatLook') === 'cards'"
ab press Escape >/dev/null
expect "关掉设置：公众号有封面的都放上了封面（防：选了不换、要重开窗口才换）" "!$T.\$('.settings') && $W.covers().length > 0"
check "分栏时列表比 reading-w 窄：铺满列表（防：比列表宽、右边被截掉）" "$W.column() === 'fill'"
check "封面在字下面，占满正文那一栏，照原图的比例，比方形还高的裁到方（防：图被拉扁、两边留白）" "$W.covers().every((one) => {
  const k = $W.box(one.querySelector('.tw-media')), t = $W.box(one.querySelector('.item-row-body'));
  const said = $W.box(one.querySelector('.item-row-rest') ?? one.querySelector('.item-row-lead'));
  const from = window.__fakeShell.items.find((item) => item.id === Number(one.dataset.itemId)).media[0], ratio = Math.max(1, from.width / from.height);
  return Math.abs(k.width / k.height - ratio) < 0.02 && Math.abs(k.left - t.left) < 0.5 && Math.abs(k.right - t.right) < 0.5 && k.top > said.bottom; })"
check "看得见的一条接一条、不叠（防：估的高和画出来的不一样，压到下一条上）" "$W.stacked()"
ab eval "$S.press('Escape')" >/dev/null
# 没过时印出窗口记的详情状态和还在走的动画（待定第 122 张：三回没过，截图里详情已经关上、卡片铺开了）
expect "Esc 关上原版：列表铺开" "($S.win().dataset.detail === 'none' && !$S.animating()) || \`详情 \${$S.win().dataset.detail}，还在动 \${$S.moving()}\`"
check "列表铺开时和推文那一栏一样宽（reading-w）、居中（防：封面太大一屏只看得到一张）" "$W.column() === 'reading'"
check "铺开时也一张接一张、不叠（防：宽了以后封面变高，还照窄的估）" "$W.stacked()"
check "工具栏的标题和头像左边对齐（防：标题和下面错开一截）" \
  "Math.abs($W.box(document.querySelector('.list-pane .tb-title')).left - $W.box($W.rows()[0].querySelector('.avatar')).left) < 0.5"
ab eval "$S.listScroller().scrollTop = $S.listScroller().scrollHeight / 2; true" >/dev/null
ab wait 300 >/dev/null
check "滚到一半还是一张接一张、不叠（防：下面那些照估的高摆，越往下错得越多）" "$W.stacked() && $W.rows().filter($W.shown).length > 1"

# —— 别的来源不跟着变
ab eval "$W.go('reddit')" >/dev/null
expect "Reddit 照放封面，不跟公众号这一项走（防：一项管到了别的来源）" "$W.rows().length > 0 && $W.covers().length > 0"

# —— 存不进后台：退回去、说为什么
ab eval "$W.go('wechat'); $T.\$('[data-foot=settings]').click()" >/dev/null
expect "再到外观" "!!$T.\$('.settings')"
ab eval "$T.tab('外观').click(); window.__fakeShell.settings.rejectChange = '资料库写不进去'; $W.pick('列表')" >/dev/null
expect "后台拒收：退回大图，说「公众号列表的排法未能保存」和原因（防：看着换了、重开又变回去）" \
  "$W.on() === '大图' && $W.toast().includes('公众号列表的排法未能保存：资料库写不进去') && localStorage.getItem('himind.wechatLook') === 'cards'"
ab eval "window.__fakeShell.settings.rejectChange = null; true" >/dev/null

# —— 键盘
ab eval "$W.looks()[1].focus(); true" >/dev/null
ab press ArrowLeft >/dev/null
expect "在「大图」上按 ←：换成列表、焦点跟过去、存进后台（防：键盘换不了）" \
  "$W.on() === '列表' && document.activeElement === $W.looks()[0] && JSON.stringify($W.saved().at(-1)) === '{\"wechat_look\":\"rows\"}'"
ab press ArrowRight >/dev/null
expect "按 →：换回大图" "$W.on() === '大图' && JSON.stringify($W.saved().at(-1)) === '{\"wechat_look\":\"cards\"}'"
ab press Escape >/dev/null

# —— 后台记着的为准（别的窗口、换了资料库时后台说的和本机留的不一样）
ab eval "window.__fakeShell.setOnline(false); window.__fakeShell.settings.wechatLook = 'rows'; window.__fakeShell.setOnline(true); true" >/dev/null
expect "后台重新连上、记着的是列表：公众号换回不放封面，本机留的也改（防：只认本机留的，和设置里写的对不上）" \
  "$W.rows().length > 0 && $W.covers().length === 0 && localStorage.getItem('himind.wechatLook') === 'rows'"
no_page_errors "公众号列表怎么排"
