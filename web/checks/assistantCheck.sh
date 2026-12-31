# 网页检查：每日检查那张单子（助手第 09 张；browserCheck.sh 拼进来跑，自己开页，用 open_shell 和 $S）。
# 单子怎么摆、不点不动、改一处撤一处、点了不改的（1）；点左边去看它，主题页小卡上也能点（2）；
# 没选模型时怎么开、正在看的边看边长、再看一回、没看完的（3）；窄窗口和以前的单子（4）。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
check_tools=$(cat <<'JS'
window.__ck = (() => {
  const S = window.__shell, F = window.__fakeShell, box = (el) => el.getBoundingClientRect();
  const nameOf = (one) => one.getAttribute('aria-label') ?? one.textContent;
  const names = (one, of = '.ck-acts') => [...one.querySelectorAll(of + ' button')].map(nameOf).join();
  const press = (one, name) => [...one.querySelectorAll('button')].find((had) => nameOf(had) === name).click();
  const go = () => S.$('.sb-nav [data-assistant]').click(), row = () => S.$('.sb-scope [data-check-row]');
  const count = (el) => el?.querySelector('.nav-row-count')?.textContent ?? '';
  const rows = () => S.$$('.ck-row'), lead = () => S.$('.ck > .ed-lead')?.textContent ?? null, all = () => S.$('.ck-all')?.textContent ?? null;
  const again = () => S.$('.tb-right [aria-label=立即检查], .tb-right [aria-label=正在检查]');
  const heads = () => S.$$('.ck .ed-h').map((one) => one.textContent).join(), way = (one) => one.querySelector('.ck-way').textContent;
  // 编的数据里这条收藏现在真的放在哪几类
  const shelves = (one) => F.items.find((had) => had.id === Number(one.dataset.editItem)).categories ?? [];
  const toast = () => S.$('.toast:not([data-leaving])')?.textContent ?? '', empty = () => S.$('.empty-state')?.textContent ?? '';
  const card = () => S.$('.ed-said'), cardActs = () => names(card(), '.ed-said-acts');
  const menu = () => S.$('.menu:not([data-leaving])');
  const pick = (name) => [...menu().querySelectorAll('[role^=menuitem]')].find((one) => one.textContent.includes(name)).click();
  const dialog = () => S.$('[role=alertdialog], [role=dialog], dialog[open]'), answer = (name) => press(dialog(), name);
  return { S, F, box, names, press, go, row, count, rows, lead, all, again, heads, way, shelves, toast, empty, card, cardActs, menu, pick, dialog, answer };
})();
true
JS
)
C=window.__ck
open_checks() {
  open_shell "?sources=all&prompts=12$1"
  ab eval "$check_tools" >/dev/null
}

if section 1 一张单子; then
open_checks '&check'
expect "侧栏「助手」后面写着还有几处没点（防：列出来了没人知道）" "$C.count($S.\$('.sb-nav [data-assistant]')) === '7'"
ab eval "$C.go()" >/dev/null
expect "点它先到这张单子：哪天看的、看了什么、几处可能有误，收藏、提示词、知识库各一组" "$S.title() === '每日检查' && $C.heads() === '收藏,提示词,知识库' && $C.rows().length === 7 \
  && $C.lead() === '已检查 14 条新收藏、3 条新提示词、6 句知识库新内容，7 处可能有误。' && $C.row().getAttribute('aria-current') === 'page' || $C.lead()"
check "一处写着从什么改成什么；没分类的写「尚未归类」（防：只写一个分类名，看不出要做什么）" "$C.way($C.rows()[0]) === '写作方法生图提示词' && $C.way($C.rows()[1]) === '尚未归类Skill' \
  && $C.way($C.rows()[4]) === '移到废纸篓' || $C.rows().map($C.way).join('；')"
check "知识库的只标变了的几个字，下面是凭的哪句原话" \
  "$C.rows()[5].querySelector('.tp-redline s').textContent === '二度' && $C.rows()[5].querySelector('.tp-redline ins').textContent === '四度' \
  && $C.rows()[5].querySelector('.ck-quote').textContent.includes('九十四度') || $C.rows()[5].textContent"
check "没点以前，编的收藏一条都没动（防：列出来的时候就改了）" "$C.shelves($C.rows()[0]).join() === '5' && !$C.shelves($C.rows()[1]).length || JSON.stringify($C.shelves($C.rows()[0]))"
check "几处的按钮、分隔线右边都齐，和工具栏那颗也齐" "(() => {
  const ends = $C.rows().map((one) => Math.round($C.box(one.querySelector('.ck-acts')).right)), bar = $C.box($S.\$('.ck-all')), round = $C.box($C.again());
  return new Set(ends).size === 1 && Math.abs(bar.right - ends[0]) <= 1 && Math.abs((bar.top + bar.bottom) - (round.top + round.bottom)) <= 1 \
  || ends.join() + ' / ' + bar.right; })()"
ab eval "window.__left = $C.box($C.rows()[0].querySelector('small')).left; $C.press($C.rows()[0], '改')" >/dev/null
expect "点「改」：真的挪过去，换成标注、撤销，字不挪，侧栏少一处" "$C.names($C.rows()[0]) === '标注,撤销这一处' && $C.shelves($C.rows()[0]).join() === '1' && $C.count($C.row()) === '6' \
  && $C.box($C.rows()[0].querySelector('small')).left === window.__left && $C.all() === '6 处都改' || $C.names($C.rows()[0])"
ab eval "$C.press($C.rows()[0], '撤销这一处')" >/dev/null
expect "撤销：放回原来那一类，又是「不改」「改」（防：撤了就没处再点）" "$C.names($C.rows()[0]) === '不改,改' && $C.shelves($C.rows()[0]).join() === '5' && $C.count($C.row()) === '7'"
ab eval "$C.press($C.rows()[1], '不改')" >/dev/null
expect "点「不改」：留在原处变淡，能放回单子，收藏没动（防：手滑点错，那一行没了）" \
  "$C.names($C.rows()[1]) === '放回单子' && 'off' in $C.rows()[1].dataset && !$C.shelves($C.rows()[1]).length && $C.count($C.row()) === '6'"
ab eval "$C.press($C.rows()[1], '放回单子')" >/dev/null
expect "放回来又能点" "$C.names($C.rows()[1]) === '不改,改' && !('off' in $C.rows()[1].dataset)"
ab eval "$S.holdToasts(); $C.press($C.rows()[1], '不改')" >/dev/null
expect "（点了一处不改）" "$C.all() === '6 处都改'"
ab eval "$S.\$('.ck-all').click()" >/dev/null
expect "「几处都改」：点过不改的那一处不动，改完提示条说改了几处" "$C.lead().endsWith('列出的都已处理。') && $C.names($C.rows()[1]) === '放回单子' && !$C.shelves($C.rows()[1]).length \
  && $C.toast().includes('已修改 6 处') && $C.all() === null && $C.count($C.row()) === '' || JSON.stringify([$C.lead(), $C.toast()])"
ab eval "[...$S.\$\$('.toast button')].find((one) => one.textContent === '撤销').click()" >/dev/null
expect "提示条上一起撤（防：一下改了六处，只能一处处撤）" "$C.all() === '6 处都改' && $C.shelves($C.rows()[0]).join() === '5' || $C.all()"
no_page_errors "每日检查：一张单子"
fi

if section 2 点左边去看; then
open_checks '&check'
ab eval "$C.go()" >/dev/null
expect "（单子开着）" "$C.rows().length === 7"
ab eval "$C.rows()[0].querySelector('.ed-open').click()" >/dev/null
expect "点一条收藏：右边打开它，单子还在" "'selected' in $C.rows()[0].dataset && $S.title() === '每日检查' && !!$S.\$('.detail-pane .detail-body') && !$S.animating()"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { key: 'j', code: 'KeyJ', bubbles: true, cancelable: true }))" >/dev/null
expect "J 看单子上的下一条（防：跳到平常列表里的下一条去）" "'selected' in $C.rows()[1].dataset && !('selected' in $C.rows()[0].dataset)"
ab eval "$S.press('Escape')" >/dev/null
expect "（关掉右边）" "!$S.\$('.ck-row[data-selected]') && !$S.animating()"
ab eval "$C.rows()[5].querySelector('.ed-open').click()" >/dev/null
expect "点知识库的一句：到那一页，字还没变，旁边小卡写着要改成什么，也有「不改」「改」" "!!$C.card() && $C.card().querySelector('.tp-redline s').textContent === '二度' \
  && $C.cardActs() === '不改,改' && $C.card().querySelector('h4').textContent === '原文写的水温不是这个数' || $C.card()?.textContent"
ab eval "$C.press($C.card(), '改')" >/dev/null
expect "在小卡上点「改」：换成标注、撤销，侧栏少一处（防：只能退回单子再点）" "$C.cardActs() === '标注,撤销' \
  && $C.count($S.\$('.sb-nav [data-assistant]')) === '6'"
ab eval "$S.\$('.tb [aria-label^=返回]').click()" >/dev/null
expect "退回来还是这张单子，那一处已经改了" "$S.title() === '每日检查' && $C.names($C.rows()[5]) === '标注,撤销这一处' || $S.title()"
ab eval "$C.rows()[3].querySelector('.ed-open').click()" >/dev/null
expect "点提示词：到提示词那一页打开它" "$S.\$('.sb-nav [data-prompts]').getAttribute('aria-current') !== null && !!$S.\$('.prompt-pane, .prompt-wall')"
no_page_errors "每日检查：点左边去看"
fi

if section 3 从没选模型到看完; then
open_checks ''
check "没选模型：侧栏不写数" "$C.count($S.\$('.sb-nav [data-assistant]')) === ''"
ab eval "$C.go()" >/dev/null
expect "（侧栏里有这一行）" "!!$C.row()"
ab eval "$C.row().click()" >/dev/null
expect "写着每天几点检查、确认后才修改，当场就能选模型（防：一页空白，不知道怎么开）" \
  "$C.empty().includes('每日检查未开启') && $C.empty().includes('每天晚上 9 点') && $C.empty().includes('确认后才修改') && !$C.again()"
ab eval "$S.\$('.empty-state button').click()" >/dev/null
expect "（挑模型的菜单出来了）" "!!$C.menu()"
ab eval "$C.pick('Claude 强')" >/dev/null
expect "先说清把什么发给谁，多久发一次（防：选完就把收藏发出去了）" \
  "$C.dialog().textContent.includes('Anthropic') && $C.dialog().textContent.includes('知识库新写的句子') && $C.dialog().textContent.includes('最近 24 小时')"
ab eval "$pace.hold('check'); $C.answer('允许并使用')" >/dev/null
expect "同意了马上开始看：侧栏一颗小点，几条灰的在等" "$C.lead() === '正在检查……' && !!$S.\$('.ck .ed-wait') && !!$C.row().querySelector('.status-dot') || $C.lead()"
ab eval "$pace.step('check'); $pace.step('check')" >/dev/null
expect "边看边列，列上来的就能点" "$C.rows().length === 3 && $C.names($C.rows()[0]) === '不改,改' && $C.lead().startsWith('正在检查 14 条新收藏') && !$C.heads()"
ab eval "$C.press($C.rows()[0], '改')" >/dev/null
expect "还在看的时候点「改」，照样改得动、撤得回来（防：要等它看完才能点）" "$C.names($C.rows()[0]) === '标注,撤销这一处' && $C.lead().startsWith('正在检查')"
ab eval "$pace.release('check')" >/dev/null
expect "看完了：三样都有，写着看了什么" \
  "$C.rows().length === 7 && $C.lead().startsWith('已检查 14 条新收藏') && !$C.row().querySelector('.status-dot') && $C.count($C.row()) === '6'"
ab eval "$C.again().click()" >/dev/null
expect "立即检查，没有新的：单子还是这一张，点过的都在（防：再看一回把没点的冲掉）" "$C.rows().length === 7 && $C.names($C.rows()[0]) === '标注,撤销这一处' && !$C.row().querySelector('.status-dot')"
ab eval "Object.assign($C.F.edits.check, { fresh: true, problem: '余额不足' }); $C.again().click()" >/dev/null
expect "没看完的写为什么、多久再来，没点的几处都带过来，又多列了一处（防：写成「没有发现问题」）" "$C.lead() === '没有检查完：余额不足。1 小时后自动重试。7 处可能有误。' && $C.rows().length === 7 || $C.lead()"
no_page_errors "每日检查：从没选模型到看完"
fi

if section 4 窄窗口和以前的单子; then
open_checks '&check'
ab eval "$C.go()" >/dev/null
expect "（单子开着）" "$C.rows().length === 7"
for width in 1140 760 520; do
  ab set viewport $width 800 >/dev/null
  expect "$width 宽：字和按钮都在这一栏里，不左右滚；窄了按钮落到字的下面、和字对齐" "(() => {
    const scroller = $S.\$('.list-pane .scroller'), one = $C.rows()[2];
    const acts = $C.box(one.querySelector('.ck-acts button')), words = $C.box(one.querySelector('[data-content]')), under = acts.top >= words.bottom - 1;
    return scroller.scrollWidth <= scroller.clientWidth && $C.box(one).right <= $C.box(scroller).right + 1 && (!under \
  || Math.abs(acts.left - words.left) <= 1)
      && ($width > 600 || under) && !$S.animating() || JSON.stringify([scroller.scrollWidth, scroller.clientWidth, acts.left, words.left, under]); })()"
done
ab set viewport 1440 900 >/dev/null
ab eval "$C.press($C.rows()[0], '改'); $C.F.edits.check.fresh = true" >/dev/null
expect "（改了一处）" "$C.names($C.rows()[0]) === '标注,撤销这一处'"
ab eval "$C.again().click()" >/dev/null
expect "有新的再看一回：换成新的一张，以前改过的那张列到「改动」里，名字后面带着哪天" \
  "$C.rows().every((one) => $C.names(one) === '不改,改') && $S.\$('.sb-scope [data-edit-row]').textContent.startsWith('每日检查 · ')"
ab eval "$S.\$('.sb-scope [data-edit-row]').click()" >/dev/null
expect "点开以前那张：只剩改过的那一处，还能撤（防：过了一天就撤不回来）" \
  "$C.rows().length === 1 && $C.names($C.rows()[0]) === '标注,撤销这一处' && !$C.again() && $C.row().getAttribute('aria-current') === null"
ab eval "$C.press($C.rows()[0], '撤销这一处')" >/dev/null
expect "撤了真的退回原来那一类" \
  "$C.F.items.find((one) => one.id === Number($C.rows()[0].dataset.editItem)).categories.join() === '5' && $C.names($C.rows()[0]) === '再改一次' \
  || $C.names($C.rows()[0])"
no_page_errors "每日检查：窄窗口和以前的单子"
fi

if section 5 没有不对的; then
open_checks '&check=none'
ab eval "$C.go()" >/dev/null
expect "（没有等着点的，点「助手」还是写过的报告）" "$S.title() === '写过的报告'"
ab eval "$C.row().click()" >/dev/null
expect "没有不对的：说清看了什么（防：空着，不知道是没看还是没问题）" "$C.empty().includes('没有需要确认的内容') && $C.empty().includes('已检查 14 条新收藏') && !!$C.again()"
ab eval "$C.again().click()" >/dev/null
expect "再看一回，没有新的：写今天又看过" "$C.empty().includes('再次检查，没有新内容') || $C.empty()"
no_page_errors "每日检查：没有不对的"
fi
