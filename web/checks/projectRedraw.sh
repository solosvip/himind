# 网页检查：重做 GitHub 项目的封面（browserCheck.sh 拼进来跑，GitHub这条线第 09 张；用 browserCheck.sh 的 open_shell、$S，projectCoverHelpers.js 的 $C）。
# 1 点一次画一张：按钮写着多少钱、连点两下只下一单、画着时写过了几秒、画好自己换上、几张都留着；
# 2 没画成：写原因、封面不动、侧栏底部点得过去、能重试、能收起来；3 还没有模型的指路、选好了回来就能用、改提示词；
# 4 几个项目一起重做：先写清约多少元、同时画设的那几张、等着的能取消。
# 假后台照模型设的同时画几张（前三段是一张）、记在内存里（fakeProjectCovers.ts），下了几单在 $F.orders。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
F=window.__fakeShell.covers
C=window.__cv
draw_posts="window.__fakeShell.sent.filter((one) => one.path === '/v1/github/covers/draw')"
# open_redraw 项目 先做什么（加模型）
open_redraw() {
  open_shell "?sources=all&projects=48"
  ab eval "$(cat "$here/projectCoverHelpers.js")" >/dev/null
  ab eval "$2; $pace.hold('redraws'); $C.go()" >/dev/null
  expect "墙在（检查自己的准备）" "$S.\$\$('.list-pane .note-card').length > 4"
  ab eval "$C.open('$1')" >/dev/null
  expect "点开 $1（检查自己的准备）" "$S.detail() === 'split' && !$S.animating() && !!$C.act('redraw') && $C.still()"
}

if section 1 画一张; then
open_redraw tidepool "$C.model()"
expect "按钮上写着一张大约多少钱（防：点了才知道要花钱）" "$C.act('redraw').textContent === '重做封面 · 约 0.24 元' && $C.task() === null"
ab eval "window.__was = $C.picture(); $C.act('redraw').click(); $C.act('redraw').click()" >/dev/null
expect "点了：按钮原地变成「正在重做封面」，不指着也看得到；侧栏底部也写着" \
  "/^正在重做封面 · \\d+ 秒\$/.test($C.drawing()) && !$C.act('redraw') && $C.task() === '正在重做封面'
    && $C.corner().every((one) => one === $S.px('--sp-12')) || $C.drawing()"
check "连点两下只下一单（防：花两份钱）" "$F.orders === 1 && $draw_posts.length === 1"
expect "秒数在走（防：一直停着，以为卡住了）" "Number(/(\\d+) 秒/.exec($C.drawing())[1]) >= 1"
check "画着的时候封面不动" "$C.picture() === window.__was"
ab eval "$C.open('hanzi-kit')" >/dev/null
expect "去看别的项目：它自己的按钮照常，侧栏底部还写着在画" "$C.act('redraw')?.textContent === '重做封面 · 约 0.24 元' && $C.task() === '正在重做封面'"
ab eval "$C.act('redraw').click()" >/dev/null
expect "设成一次一张、前一张还没画好时再点一个：排着，写「等待重做封面」" \
  "$C.drawing() === '等待重做封面' && $F.orders === 1 && $C.task() === '正在重做 2 个封面' || $C.task()"
ab eval "$pace.step('redraws')" >/dev/null
expect "前一张画好了，排着的接着画" "/^正在重做封面 · /.test($C.drawing()) && $F.orders === 2"
ab eval "$C.act().click()" >/dev/null
expect "画着的时候点开「更换封面」（检查自己的准备）" "$C.says() === '默认封面|选择图片' && $C.worn() === 0 || $C.says()"
ab eval "$pace.step('redraws')" >/dev/null
expect "画好了，开着的面板跟着多一张、圈过去（防：封面换了，面板还圈着默认那张）" \
  "/^默认封面\\|重做 · .+\\|选择图片\$/.test($C.says()) && $C.worn() === 1 && $C.both(1) || $C.says()"
expect "都画好了：侧栏底部那一行收走" "$C.task() === null"
ab press Escape >/dev/null
menus_gone
ab eval "$C.open('tidepool')" >/dev/null
expect "回到前一个：已经换上新画的那张，按钮回来了" \
  "$C.act('redraw')?.textContent === '重做封面 · 约 0.24 元' && $C.still() && $C.picture() !== window.__was && !$S.animating()"
ab eval "$C.act().click()" >/dev/null
expect "「更换封面」里多了一张「重做」，圈着它；原来的几张都在" \
  "/^默认封面\\|HiGitHub 封面\\|自选 · .+\\|重做 · .+\\|选择图片\$/.test($C.says()) && $C.worn() === 3 && $C.both(3) || $C.says()"
ab eval "$C.cells()[0].click()" >/dev/null
expect "换回默认的" "$C.worn() === 0 && $C.both(0) && $C.picture() === window.__was"
ab eval "$C.cells()[3].click()" >/dev/null
expect "再换过去" "$C.worn() === 3 && $C.both(3)"
check "一共两单，一单没多" "$F.orders === 2"
no_page_errors "重做封面：画一张"
fi

if section 2 没画成; then
open_redraw tidepool "$C.model(); $F.drawProblem = '账户余额不足（402）'"
ab eval "window.__was = $C.picture(); $C.act('redraw').click()" >/dev/null
expect "在画（检查自己的准备）" "!!$C.drawing()"
ab eval "$pace.step('redraws')" >/dev/null
expect "没画成：封面上写后台说的原因，封面不动，重试的按钮写着还要多少钱" \
  "$C.trouble() === '未能重做封面：账户余额不足（402）' && $C.picture() === window.__was && $C.troubleAct(0).textContent === '重试 · 约 0.24 元'
    && !$C.act('redraw')"
expect "侧栏底部写有一个没成" "$C.task() === '1 个封面未能重做'"
ab eval "document.querySelector('.sb-nav [data-source=\"x\"]').click()" >/dev/null
expect "到推文那一页，那一行还在（检查自己的准备）" "!!$S.\$('.item-row') && !!$C.task()"
ab eval "$S.\$('.sb-task').click()" >/dev/null
expect "点开：哪个项目、为什么" "/shoreline-ai\\/tidepool[^]*账户余额不足（402）/.test($S.\$('.menu:not([data-leaving])')?.innerText)"
ab eval "[...$S.\$\$('.menu:not([data-leaving]) .menu-item')].find((one) => one.textContent.includes('tidepool')).click()" >/dev/null
expect "点它：到那个项目，原因还写着" "$C.trouble() === '未能重做封面：账户余额不足（402）'"
ab eval "$C.troubleAct(0).click()" >/dev/null
expect "重试：又下一单，那一条换成在画" "$C.trouble() === null && /^正在重做封面/.test($C.drawing()) && $F.orders === 2"
ab eval "$pace.step('redraws')" >/dev/null
expect "又没成（检查自己的准备）" "!!$C.trouble()"
ab eval "$C.troubleAct(1).click()" >/dev/null
expect "点关闭：那一条收走，按钮回来，侧栏底部也收走，不再下单" \
  "$C.trouble() === null && !!$C.act('redraw') && $C.task() === null && $F.orders === 2"
ab eval "$F.drawProblem = '等待 20 分钟后仍未收到图片'; $F.drawKept = true; $C.act('redraw').click()" >/dev/null
expect "再点一次，下第三单（检查自己的准备）" "!!$C.drawing() && $F.orders === 3"
ab eval "$pace.step('redraws')" >/dev/null
expect "没等到、那边可能已经画好的：按钮是「继续获取」，不写钱" \
  "$C.trouble() === '未能重做封面：等待 20 分钟后仍未收到图片' && $C.troubleAct(0).textContent === '继续获取'"
ab eval "$F.drawProblem = null; $C.troubleAct(0).click()" >/dev/null
expect "点它：接着在画，不重新下单" "$C.trouble() === null && !!$C.drawing() && $F.orders === 3"
ab eval "$pace.step('redraws')" >/dev/null
expect "拿到了：换上那一张" "!!$C.act('redraw') && $C.picture() !== window.__was && $F.orders === 3"
no_page_errors "重做封面：没画成"
fi

if section 3 还没有模型; then
open_redraw tidepool "true"
ab eval "$C.act('redraw').click()" >/dev/null
expect "一个图片生成模型都没有：按钮不写价钱，点了说要先添加" \
  "$C.act('redraw').textContent === '重做封面' && $C.toast() === '重做封面需要先添加图片生成模型' && $F.orders === 0"
ab eval "$S.\$('.toast:not([data-leaving]) button').click()" >/dev/null
expect "点「添加模型」：到设置「模型」" "!!$S.\$('.settings[data-tab=\"模型\"]')"
ab eval "$C.model(false); $S.\$('.sb [data-leave]').click()" >/dev/null
expect "回到项目（检查自己的准备）" "!!$C.act('redraw')"
ab eval "$C.act('redraw').click()" >/dev/null
expect "有模型、没选给它：说没选" "$C.toast() === '未给「重做封面」选择模型'"
ab eval "[...$S.\$\$('.toast:not([data-leaving]) button')].find((one) => one.textContent === '选择模型').click()" >/dev/null
cover_row="$S.\$('.settings [data-row=\"重做封面\"]')"
expect "点「选择模型」：到设置「AI 功能」；没选时没有「编辑提示词」" \
  "!!$cover_row?.querySelector('.select') && $cover_row.querySelectorAll('button:not(.select)').length === 0"
ab eval "$cover_row.querySelector('.select').click()" >/dev/null
expect "只列得出图片生成模型（防：选了翻译用的，点重做才说画不了）" \
  "[...$S.\$\$('.menu:not([data-leaving]) .menu-item')].map((one) => one.textContent).join() === '不使用,画封面'"
ab eval "[...$S.\$\$('.menu:not([data-leaving]) .menu-item')].at(-1).click()" >/dev/null
expect "选好了：多一颗「编辑提示词」" "$cover_row.querySelector('button:not(.select)')?.textContent === '编辑提示词'"
ab eval "$cover_row.querySelector('button:not(.select)').click()" >/dev/null
sheet="$S.\$('.sheet:not([data-leaving])')"
sheet_button() { print -r -- "[...$sheet.querySelectorAll('button')].find((one) => one.textContent === '$1')"; }
expect "打开：是自带的那份，「恢复默认」点不了" \
  "$sheet?.querySelector('textarea').value.includes('{项目介绍}') && $(sheet_button 恢复默认).disabled"
write_prompt() {
  ab eval "(() => { const box = $sheet.querySelector('textarea');
    Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value').set.call(box, '$1');
    box.dispatchEvent(new Event('input', { bubbles: true })); return true; })()" >/dev/null
}
write_prompt "给 {项目名} 画一张"
ab eval "$(sheet_button 保存).click()" >/dev/null
expect "少了要换掉的那一处：说缺哪个，不关窗口（防：画出来的图不知道是哪个项目的）" \
  "$sheet.querySelector('.set-form-status').textContent === '保存失败：提示词中需要保留 {项目介绍}' && $F.prompt === null"
write_prompt "给 {项目名} 画一张：{项目介绍}"
ab eval "$(sheet_button 保存).click()" >/dev/null
expect "存好了，窗口关上" "!$sheet && $F.prompt === '给 {项目名} 画一张：{项目介绍}'"
ab eval "$cover_row.querySelector('button:not(.select)').click()" >/dev/null
expect "再打开是改过的那份，「恢复默认」点得了" \
  "$sheet?.querySelector('textarea').value === '给 {项目名} 画一张：{项目介绍}' && !$(sheet_button 恢复默认).disabled"
ab eval "$(sheet_button 恢复默认).click()" >/dev/null
expect "恢复默认：框里换回自带的那份" \
  "$F.prompt === null && $sheet.querySelector('textarea').value.length > 100 && $(sheet_button 恢复默认).disabled"
ab eval "$(sheet_button 取消).click()" >/dev/null
expect "窗口关上（检查自己的准备）" "!$sheet"
ab eval "$S.\$('.sb [data-leave]').click()" >/dev/null
expect "回到项目：按钮写着价钱，能用了" "$C.act('redraw')?.textContent === '重做封面 · 约 0.24 元'"
no_page_errors "重做封面：还没有模型"
fi

if section 4 几个一起; then
open_shell "?sources=all&projects=48"
ab eval "$(cat "$here/projectCoverHelpers.js")" >/dev/null
ab eval "$C.model(true, 2); $pace.hold('redraws'); $C.go()" >/dev/null
expect "首页在（检查自己的准备）" "!!$C.tile('tidepool') && !!$C.tile('hanzi-kit')"
ab eval "$C.menu('tidepool')" >/dev/null
expect "右键一个项目：有「重做封面」" "$C.entries().includes('重做封面')"
ab eval "$C.choose('重做封面')" >/dev/null
expect "先问：写着哪个、约多少元，还没下单（防：点错了就花一张的钱）" \
  "$C.ask()?.includes('重做「tidepool」的封面？') && $C.ask().includes('约 0.24 元') && $F.orders === 0 || $C.ask()"
ab eval "$C.answer('取消')" >/dev/null
expect "取消：一单都没下" "$C.ask() === null && $F.orders === 0 && $C.task() === null"
ab eval "$C.pick('tidepool', 'nightshift', 'lens-ocr', 'hanzi-kit')" >/dev/null
expect "挑了四个：工具栏上有「重做封面」" "$S.title() === '已选 4 条' && !!$S.\$('.list-pane .tb [data-act=redraw]')"
ab eval "$S.\$('.list-pane .tb [data-act=redraw]').click()" >/dev/null
expect "写着四张一共约多少元、最多同时几张（防：只写一张的价钱）" \
  "['重做 4 个项目的封面？', '4 张', '约 0.96 元', '最多同时生成 2 张'].every((one) => $C.ask()?.includes(one)) || $C.ask()"
ab eval "$C.answer('重做')" >/dev/null
expect "确认：排上四个，同时画的是设的那两张（防：一下子全发出去被接口拦，或者一张张等）" \
  "$C.task() === '正在重做 4 个封面' && $F.orders === 2 && [...$F.redraws.values()].filter((one) => one.since).length === 2"
ab eval "$pace.step('redraws')" >/dev/null
expect "画好一张，排着的接着画一张" "$C.task() === '正在重做 3 个封面' && $F.orders === 3"
ab eval "$S.\$('.sb-task').click()" >/dev/null
expect "点开侧栏那一行：在画的写着名字，等着的能一起取消" "$C.entries().includes('取消等待中的 1 个') || $C.entries().join()"
ab eval "$C.choose('取消等待中的 1 个')" >/dev/null
expect "取消：在画的两张照画，等着的那张不画了、不花钱" "$C.task() === '正在重做 2 个封面' && $F.orders === 3"
ab eval "$pace.step('redraws'); $pace.step('redraws')" >/dev/null
expect "都画好了：侧栏那一行收走，一共三单" "$C.task() === null && $F.orders === 3 && $F.redraws.size === 0"
no_page_errors "重做封面：几个一起"
fi
