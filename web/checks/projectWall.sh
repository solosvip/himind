# 网页检查：GitHub 的封面墙（GitHub这条线第 03 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 1 墙：侧栏自成一行、不自动点开、封面 2:1、多宽都排满、那句话怎么折、键盘走得到（首页的输入框、分类条、时间轴在 projectHome.sh）；2 星图：关开一样、换分类变色，空的、只有一个；
# 3 几个来源混着排时一行一个，几千个只画看得见的。
ab set viewport 1440 900 >/dev/null
project_tools=$(cat <<'JS'
window.__pj = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const cards = () => S.$$('.list-pane .note-card').sort((a, b) => a.getAttribute('aria-posinset') - b.getAttribute('aria-posinset'));
  const box = (el) => { const r = el.getBoundingClientRect(); return { x: r.left, y: r.top, w: r.width, h: r.height, right: r.right, bottom: r.bottom }; };
  const near = (a, b) => Math.abs(a - b) <= 0.6;
  const name = (card) => card.querySelector('.project-name').textContent;
  const card = (called) => cards().find((one) => name(one) === called);
  // 第一排有几张
  const cols = () => {
    const all = cards().map(box), top = Math.min(...all.map((b) => b.y));
    return all.filter((b) => near(b.y, top));
  };
  // 哪里不对：封面不是 2:1、比那一列窄、一排里高低不齐、左右没顶到边
  const wrong = () => {
    const pane = box(S.$('.list-pane')), row = cols(), out = [];
    for (const one of cards()) {
      const img = box(one.querySelector('.card-img'));
      if (Math.abs(img.w / img.h - 2) > 0.01 || !near(img.w, box(one).w)) out.push(['封面', name(one), img.w, img.h]);
    }
    const sides = [row[0].x - pane.x, pane.right - row.at(-1).right];
    if (!sides.every((n) => near(n, S.px('--row-x')))) out.push(['左右', ...sides]);
    const gaps = row.slice(1).map((b, i) => b.x - row[i].right);
    if (gaps.some((n) => n < 24 || Math.abs(n - gaps[0]) > 1.6)) out.push(['缝', ...gaps]);
    return out;
  };
  // 逗号之间那一段一行放得下、却从中间折了的
  const cut = () => cards().flatMap((one) => {
    const parts = [...one.querySelectorAll('.project-line[data-even] .project-line-part')];
    return parts.length > 1 ? parts.filter((p) => box(p).h > 23 && p.textContent.length * 15 <= box(one).w).map((p) => p.textContent) : [];
  });
  const tall = (called) => { const line = card(called)?.querySelector('.project-line'); return line ? Math.round(box(line).h) : 0; };
  // 星图：画成什么样（整张）；星星在哪（去掉颜色和左上角的图标）
  const chart = (called) => decodeURIComponent(card(called)?.querySelector('[data-star-chart] img')?.src ?? '');
  const stars = (called) => [...chart(called).matchAll(/<circle cx="([^"]*)" cy="([^"]*)"/g)].map((one) => one[1] + ',' + one[2]).join(' ');
  const go = () => S.$('.sb-nav [data-source="github"]').click();
  const chosen = () => cards().find((one) => one.hasAttribute('data-selected'));
  // 选中的那张整张看得见（工具栏下面、窗口底上面）
  const whole = () => { const b = chosen() && box(chosen()); return !!b && b.y >= 54 && b.bottom <= innerHeight; };
  const pick = (called) => S.$$('.panel .pick-row').find((one) => one.querySelector('.pick-name').textContent === called).click();
  const type = (el, text) => {
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, text);
    el.dispatchEvent(new Event('input', { bubbles: true }));
  };
  // 混着排的一行：小封面 2:1、和行头的名字左对齐，项目名在它右边、上沿一样高
  const tidy = (row) => {
    const at = (what) => box(row.querySelector(what)), cover = at('.project-row-cover'), title = at('.project-name');
    return near(cover.w, 2 * cover.h) && near(cover.x, at('.item-row-name').x) && near(title.y, cover.y) && title.x > cover.right;
  };
  const segment = (word) => S.$$('.list-pane .segmented-option').find((one) => one.textContent.includes(word)).click();
  const said = () => S.$('.empty-state')?.innerText.replace(/\s+/g, ' ') ?? '';
  return { cards, box, near, name, card, cols, wrong, cut, tall, chart, stars, go, chosen, whole, pick, type, tidy, segment, said, F };
})(); true
JS
)
J=window.__pj
# 开一页有 $1 个项目的，点进 GitHub
open_projects() { open_shell "?sources=all&projects=$1"; ab eval "$project_tools" >/dev/null; ab eval "$J.go()" >/dev/null; }

if section 1 墙; then
open_projects 60
expect "点「GitHub」是整面墙，不自动打开第一个（防：一进来右边占掉一半，墙只剩两列）" \
  "$S.title() === '全部项目' && $S.detail() === 'none' && $J.cards().length > 8 || $S.title() + $S.detail() + $J.cards().length"
check "侧栏里它自成一行，在知识库底下，不在来源格子里" "(() => { const row = $S.\$('.sb-nav [data-source=github]'), kb = $S.\$('.sb-nav [data-kb]'); \
  return !row.closest('.sb-sources') && $J.near($J.box(row).x, $J.box(kb).x) && $J.box(row).y > $J.box(kb).y \
    && $J.box(row).y < $J.box($S.\$('.sb-sources')).y; })()"
expect "四列，封面都是 2:1，左右顶到边、列缝一样宽" "$J.cols().length === 4 && $J.wrong().length === 0 || JSON.stringify([$J.cols().length, $J.wrong()])"
check "悬停说明写着几条、⌘2（防：别的来源有，这一行没有）" "(() => { const row = $S.\$('.sb-nav [data-source=github]'); \
  return row.dataset.tip === 'GitHub · 60 条' && row.dataset.tipKey === '⌘2' || JSON.stringify(row.dataset); })()"
check "有封面的用封面，没有的画星图" "$J.cards().every((one) => { const item = $J.F.items.find((two) => two.id === Number(one.dataset.itemId)); \
  return !!one.querySelector('[data-star-chart]') === !(item.media?.length); })"
# 从最窄到最宽
for at in "520 1" "900 2" "1180 3" "1600 4" "2200 6"; do
  ab set viewport ${at% *} 900 >/dev/null
  expect "窗口宽 ${at% *}：排 ${at#* } 列，封面不变形，右边不留空" \
    "$J.cols().length === ${at#* } && $J.wrong().length === 0 || JSON.stringify([$J.cols().length, $J.wrong()])"
  check "那句话在逗号后面折，一段放得下一行的不从中间折（宽 ${at% *}）" "$J.cut().length === 0 || $J.cut().join('、')"
done
ab set viewport 1440 900 >/dev/null
expect "窗口变回来" "$J.cols().length === 4 && $J.wrong().length === 0"
# 键盘：J 一张张走，↑↓ 走同一列
ab eval "$S.hits('KeyJ', 'j', 5)" >/dev/null
expect "按五下 J：走到第五个，不用先点开（防：键盘走不到右边几列）" "$J.name($J.chosen()) === 'hanzi-kit' && $S.detail() === 'none' || $J.name($J.chosen())"
ab eval "$S.hits('ArrowDown', 'ArrowDown', 4, 80)" >/dev/null
expect "↓ 走同一列，走到窗口外面的跟着滚出来、整张看得见" "$J.chosen()?.getAttribute('aria-posinset') === '21' && $J.whole() \
  || JSON.stringify([$J.chosen()?.getAttribute('aria-posinset'), $J.chosen() && $J.box($J.chosen())])"
ab eval "$S.hit('Enter')" >/dev/null
expect "回车打开：墙变窄，列数变少，选中的那张还整张看得见" "$S.detail() === 'split' && !$S.animating() && $J.cols().length === 2 && $J.whole() \
  || JSON.stringify([$S.detail(), $J.cols().length, $J.chosen() && $J.box($J.chosen())])"
expect "变窄以后封面照样 2:1、左右顶到边" "$J.wrong().length === 0 || JSON.stringify($J.wrong())"
no_page_errors "GitHub：墙"
fi

if section 2 星图、空的; then
open_projects 48
expect "没归类的星图是灰的（检查自己的准备）" "$J.chart('hanzi-kit').includes('#6B7280')"
ab eval "sessionStorage.setItem('chart', $J.chart('hanzi-kit')); true" >/dev/null
open_projects 48
expect "关掉再打开：同一个项目的星图一个字不差（防：每次换一张，认不出来）" "$J.chart('hanzi-kit') !== '' && $J.chart('hanzi-kit') === sessionStorage.getItem('chart')"
check "别的项目不是这一张" "$J.stars('otter-sync') !== $J.stars('hanzi-kit') && $J.stars('hanzi-kit') !== ''"
ab eval "window.__stars = $J.stars('hanzi-kit'); $J.card('hanzi-kit').querySelector('[aria-label=\"放进分类\"]').click()" >/dev/null
expect "放进分类的小面板列着 GitHub 自己那十二个" "$S.\$\$('.panel .pick-name').length === 12"
ab eval "$J.pick('开发与编程')" >/dev/null
expect "放进「开发与编程」：星图当场换成蓝的，星星还在原处" "$J.chart('hanzi-kit').includes('#2563EB') && !$J.chart('hanzi-kit').includes('#6B7280') \
  && $J.stars('hanzi-kit') === window.__stars"
ab press Escape >/dev/null
expect "收起小面板" "!$S.\$('.panel')"
ab eval "sessionStorage.removeItem('chart'); $S.\$('.list-pane .scroller').scrollTop = 99999; true" >/dev/null
expect "没写简介的不留空行；英文长简介两行、后面省略；特别长的名字一行" "$J.tall('pebble-works-2') === 0 && !!$J.card('pebble-works-2') && (() => { \
  const long = $J.cards().at(-1), line = long.querySelector('.project-line'); \
  return Math.round($J.box(line).h) === 44 && line.scrollHeight > line.clientHeight && $J.box(long.querySelector('.project-name')).h < 30; })()"

open_projects 1
expect "只有一个：封面在左、字在右，封面不超过六百来宽（防：一张封面占满屏）" "$J.cards().length === 1 && $J.box($J.cards()[0].querySelector('.card-img')).w <= $S.px('--home-solo-cover') \
  && $J.box($J.cards()[0].querySelector('.home-text')).x > $J.box($J.cards()[0].querySelector('.card-img')).right \
  && $J.near($J.box($J.cards()[0]).x - $J.box($S.\$('.list-pane')).x, $S.px('--row-x'))"
ab eval "$J.segment('星标')" >/dev/null
expect "筛选里没有：写明没有星标的项目" "$J.said().startsWith('没有星标的项目') || $J.said()"
ab eval "$J.segment('全部')" >/dev/null
expect "回到全部（检查自己的准备）" "$J.cards().length === 1"
ab eval "$J.F.items = $J.F.items.filter((one) => one.source !== 'github'); $J.F.setOnline(false); $J.F.setOnline(true)" >/dev/null
expect "一个都没有（检查自己的准备）" "$J.cards().length === 0"
expect "一个都没有：当场就能填用户名（防：空着不知道怎么用；一步步怎么走在 projectStart.sh）" \
  "$S.\$('.home-start')?.dataset.step === 'ask' && !!$S.\$('.home-start input') && $J.said() === '' || $J.said()"
ab eval "Object.assign(window.__fakeShell.stars, { stage: 'following', on: true, user: 'made-up-reader', left: 0 })" >/dev/null
expect "填过用户名、还没有的：说清标了星就自动收，能去看设置（防：以为没填上，又填一遍）" \
  "!$S.\$('.home-start') && $J.said().includes('尚无 GitHub 项目') && $J.said().includes('自动收藏') && $J.said().endsWith('查看星标设置') || $J.said()"
no_page_errors "GitHub：星图、空的"
fi

if section 3 混着排、几千个; then
open_shell "?sources=all&projects=48"
ab eval "$project_tools" >/dev/null
ab eval "$S.slotKey(2)" >/dev/null
expect "⌘2 去 GitHub，原来那几格往后挪一位" "$S.title() === '全部项目' && $S.\$('.sb-source').dataset.tipKey === '⌘3' || $S.title()"
ab eval "$S.\$('.sb-search .search-entry').click()" >/dev/null
expect "搜索面板开了" "!!$S.\$('.search-panel .search-input')"
ab eval "$J.type($S.\$('.search-panel .search-input'), 'er')" >/dev/null
expect "框里是要搜的字" "$S.\$('.search-panel .search-input').value === 'er'"
ab eval "$S.\$('.search-panel .search-input').dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }))" >/dev/null
rows="$S.\$\$('.item-row[data-row=project]')"
expect "全部来源一起搜：项目一行一个，写着来自 GitHub" "$rows.length > 2 && $rows.every((one) => one.querySelector('.item-row-after').textContent === 'GitHub')"
expect "左边 2:1 的小封面，右边名字和那句话，和行头的名字左对齐；每行一样高（防：估的高不对，行和行叠住）" \
  "$rows.every((one) => $J.tidy(one) && $J.near($J.box(one).h, $J.box(${rows}[0]).h))"
check "搜到的字标黄" "$rows.some((one) => one.querySelector('.project-name mark')?.textContent === 'er')"

open_projects 3000
expect "三千个：只画看得见的几十个" "$J.cards().length > 8 && $J.cards().length < 60 && $S.\$('.home-find-count').dataset.count === '3000' \
  || $J.cards().length + ' ' + $S.\$('.home-find-count').dataset.count"
ab eval "$S.\$('.list-pane .scroller').scrollTop = 60000; true" >/dev/null
expect "滚到老远：画的还是几十个，排得齐" "$J.cards().length > 8 && $J.cards().length < 60 && $J.wrong().length === 0 || JSON.stringify([$J.cards().length, $J.wrong()])"
no_page_errors "GitHub：混着排、几千个"
fi
