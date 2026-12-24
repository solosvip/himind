# 网页检查：点开一个 GitHub 项目（GitHub这条线第 04 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 假外框里每个项目点开有什么写在 fakeProjectPage.ts：大多有英文说明书，hanzi-kit 是中文的，pebble-works 什么都没写，bookmark-attic 已归档，lens-ocr 有几万字。
# 1 点开：从上到下有什么、没有的不留空、换一个、关掉以后墙停在原处；2 说明书：标题条、代码和表格、页内跳转、翻译；3 放大读：目录、几万字的、连着点。
ab set viewport 1440 900 >/dev/null
detail_tools=$(cat <<'JS'
window.__pd = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const box = (el) => { const r = el.getBoundingClientRect(); return { x: r.left, y: r.top, w: r.width, h: r.height, right: r.right, bottom: r.bottom }; };
  const near = (a, b, by = 1) => Math.abs(a - b) <= by;
  const d = (sel) => S.$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const dd = (sel) => S.$$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const card = (called) => S.$$('.project-list .note-card').find((one) => one.querySelector('.project-name').textContent === called);
  // 要滚到了才画出来的：先滚到它跟前
  const id = (called) => F.items.find((one) => one.source === 'github' && one.lead === called)?.id;
  const open = (called) => card(called).click();
  const name = () => d('.project-detail-name')?.textContent ?? '';
  // 中间那几个点是样式画的（::before）：量它真的画了，再照它拼起来
  const facts = () => [...(d('.project-detail-facts')?.children ?? [])]
    .map((one) => getComputedStyle(one, '::before').content.replace(/["]|none/g, '').replace('·', ' · ') + one.innerText.trim()).join('');
  const text = (sel) => d(sel)?.textContent.trim() ?? null;
  const scroller = () => d('.scroller');
  const wall = () => S.$('.list-pane .scroller');
  const heads = (level) => dd('.project-readme .md-body ' + level).map((one) => one.textContent);
  const head = (called) => dd('.project-readme .md-body :is(h2, h3)').find((one) => one.textContent === called);
  const link = (called) => dd('.project-readme .md-link').find((one) => one.textContent === called);
  const bar = () => d('.project-readme .section-bar');
  // 一节停在标题条下面：离它 16，没钻到后面
  const under = (called) => near(box(head(called)).y, box(bar()).bottom + 16, 2);
  const translate = () => d('.project-readme .td-translate button') ?? d('.project-detail-acts .td-translate button');
  const press = (label) => d(`.tb [aria-label="${label}"]`).click();
  const opened = () => F.sent.filter((one) => one.type === 'open').at(-1)?.url ?? null;
  const lit = () => S.$('.toc-side .toc-link[data-on]')?.textContent ?? null;
  const toc = (called) => S.$$('.toc-side .toc-link').find((one) => one.textContent === called);
  const go = () => S.$('.sb-nav [data-source="github"]').click();
  return { box, near, d, dd, card, id, open, name, facts, text, scroller, wall, heads, head, link, bar, under, translate, press, opened, lit, toc, go, F };
})(); true
JS
)
D=window.__pd
open_wall() { open_shell "?sources=all&projects=48"; ab eval "$detail_tools" >/dev/null; ab eval "$D.go()" >/dev/null; expect "墙在（检查自己的准备）" \
  "!!$D.card('tidepool')"; }

if section 1 点开; then
open_wall
ab eval "$D.open('tidepool')" >/dev/null
expect "点墙上一个：从右边滑出来，墙还看得见" "$S.detail() === 'split' && !$S.animating() && $D.name() === 'tidepool' && !!$D.card('tidepool') || $S.detail() + $D.name()"
check "封面铺满这一栏、2:1，和墙上是同一张（防：点开换了一张图，认不出是刚才那个）" "(() => { const img = $D.d('.project-detail-cover img'), b = $D.box(img); \
  return $D.near(b.w / b.h, 2, 0.01) && $D.near(b.w, $D.box($D.d('.project-detail')).w) \
  && img.src === $D.card('tidepool').querySelector('.card-img img').src; })()"
check "作者、星数、语言、许可证排成一行；不写哪天点的星" "$D.facts() === 'shoreline-ai · 2.5万 · Python · MIT' && $D.box($D.d('.project-detail-facts')).h <= 24 || $D.facts()"
expect "一句话、话题、说明书都在，次序从上到下" "(() => { \
  const all = ['detail-cover', 'detail-name', 'detail-facts', 'detail-line', 'detail-acts', 'detail-topics', 'readme'].map((one) => $D.d('.project-' + one)); \
  const tops = all.map((el) => el && $D.box(el).y); return tops.every((y, n) => y !== null && (n === 0 || y > tops[n - 1])) \
  || JSON.stringify(tops); })()"
check "话题一个个列着" "$D.dd('.project-detail-topics .tag').length === 4"
check "说明书开头的大标题就是项目名的，不再写一遍（防：封面底下连着两个一样的名字）" "!$D.d('.project-readme-title') && !$D.d('.project-readme h1')"
check "没有官网的不留按钮" "$D.dd('.project-detail-acts .button').length === 1"
ab eval "$D.d('.project-detail-acts .button').click()" >/dev/null
expect "「打开 GitHub」：浏览器打开项目主页" "$D.opened() === 'https://github.com/shoreline-ai/tidepool' || $D.opened()"
check "工具栏那颗也说去哪（防：写「打开原文」，不知道会打开什么）" "!!$D.d('.tb [aria-label=\"在浏览器打开 GitHub\"]')"
check "最底下一条和别的来源一样：分类、为什么收、知识库、复制路径、在访达中显示" "(() => { const said = $S.\$('.detail-pane .pane-foot').innerText; \
  return said.includes('分类') && said.includes('为什么收') && $S.\$\$('.detail-pane .pane-foot button').length >= 5; })()"

# 换一个
ab eval "window.__at = $D.box($S.\$('.detail-pane')).x; $D.open('hanzi-kit')" >/dev/null
expect "再点一个：这一栏不动，换成它（防：整栏关了又开一遍）" "$D.name() === 'hanzi-kit' && $D.box($S.\$('.detail-pane')).x === window.__at && $S.detail() === 'split'"
expect "没封面的，点开也是墙上那张星图" "$D.d('.project-detail-cover img').src.length > 100 \
  && $D.d('.project-detail-cover img').src === $D.card('hanzi-kit').querySelector('.card-img img').src"
expect "中文的说明书不放「翻译」；大标题和项目名不一样的写出来" "$D.text('.project-readme-title') === '汉字工具箱' && !$D.translate() || $D.text('.project-readme-title')"

# 关掉
ab eval "$D.wall().scrollTop = 700; true" >/dev/null
expect "往下滚一截（检查自己的准备）" "$D.wall().scrollTop === 700 && !!$D.card('plotwise')"
ab eval "$D.open('plotwise'); window.__y = $D.box($D.card('plotwise')).y; true" >/dev/null
expect "换成下面的一个，墙不跟着滚" "$D.name() === 'plotwise' && $D.near($D.box($D.card('plotwise')).y, window.__y)"
ab eval "$S.hit('Escape')" >/dev/null
expect "Esc：墙又铺满，刚才那个还看得见、圈着（防：关了不知道刚才看到哪）" "$S.detail() === 'none' && !$S.animating() && !!$D.card('plotwise')?.hasAttribute('data-selected') \
  && $D.box($D.card('plotwise')).y > 54 && $D.box($D.card('plotwise')).bottom < innerHeight + 200 \
  || JSON.stringify([$S.detail(), $D.card('plotwise') && $D.box($D.card('plotwise'))])"

# 少几样的
ab eval "$D.wall().scrollTop = 1700; true" >/dev/null
expect "滚到最后几种（检查自己的准备）" "!!$D.card('pebble-works') && !!$D.card('bookmark-attic')"
ab eval "$D.open('pebble-works')" >/dev/null
expect "什么都没写的：封面、名字、星数、按钮，别的都不出现、不留空框" "$D.name() === 'pebble-works' && !$S.animating() && !$D.d('.project-detail-line') \
  && !$D.d('.project-detail-topics') && !$D.d('.project-readme') && !$D.d('.toc-button') && !$D.translate() \
  && $D.facts() === 'pebble-lab · 458 · Fennel' || $D.facts()"
ab eval "$D.open('bookmark-attic')" >/dev/null
expect "归档了的写明作者不再维护；有官网的多一颗按钮" "$D.text('.project-detail-archived') === '已归档，作者不再维护' && $D.dd('.project-detail-acts .button').length === 2"
ab eval "$D.dd('.project-detail-acts .button')[1].click()" >/dev/null
expect "点「官网」：浏览器打开它自己的网站" "$D.opened() === 'https://bookmark-attic.example.com' || $D.opened()"
no_page_errors "GitHub：点开"
fi

if section 2 说明书; then
open_wall
ab eval "$D.open('tidepool')" >/dev/null
expect "说明书画出来了：标题条写着读多久，右边有「翻译」" "$S.detail() === 'split' && !$S.animating() && /^约 \\d+ 分钟读完\$/.test($D.text('.section-bar-note')) \
  && $D.translate()?.textContent === '翻译'"
check "小标题分两级：节是节、节里的是节里的" "$D.heads('h2').includes('Install') && $D.heads('h3').join() === 'From source' || $D.heads('h2') + '|' + $D.heads('h3')"
check "长代码不折行，在自己框里横着滑；这一栏不跟着变宽" "(() => { const pre = $D.dd('.project-readme .md-code pre')[0]; \
  return pre.scrollWidth > pre.clientWidth + 100 && $D.near($D.box(pre.parentElement).w, $D.box($D.d('.project-detail')).w) \
  && $D.scroller().scrollWidth <= $D.scroller().clientWidth; })()"
check "「复制」和第一行一条中线，在框里面" "(() => { \
  const code = $D.d('.project-readme .md-code'), copy = $D.box(code.querySelector('.md-code-copy')), top = $D.box(code.querySelector('pre')).y; \
  return $D.near(copy.y + copy.h / 2, top + 9) && copy.right < $D.box(code).right; })()"
check "表格里一个词不从中间断开（防：Since 断成 Sin、ce 两截）" \
  "(() => { const th = $D.dd('.project-readme .md-table th').find((one) => one.textContent === 'Since'); return $D.box(th).h <= 36 || $D.box(th).h; })()"
ab eval "$D.link('Install').click()" >/dev/null
expect "点说明书里指到自己一节的：滑过去，停在标题条下面（防：打开浏览器去 GitHub，或者标题钻到标题条后面）" "$D.under('Install') || JSON.stringify([$D.box($D.head('Install')), $D.box($D.bar())])"
expect "标题条停在工具栏下面、铺满这一栏，工具栏写着项目名" "(() => { const b = $D.box($D.bar()), pane = $D.box($S.\$('.detail-pane')); \
  return $D.near(b.y, $D.box($S.\$('.detail-pane .edge')).bottom) && $D.near(b.x, pane.x) && $D.near(b.right, pane.right) \
  && $S.\$('.detail-pane .tb .tb-h-name').textContent === 'tidepool'; })()"
ab eval "$D.link('What it can read').click()" >/dev/null
expect "名字里带 & 的那一节也跳得到（防：GitHub 写成两个连字符，对不上）" "$D.under('What it can & cannot read')"
ab eval "$D.link('full guide').click()" >/dev/null
expect "指到外面的：浏览器打开" "$D.opened() === 'https://docs.example.com/tidepool' || $D.opened()"
ab eval "$D.translate().click()" >/dev/null
expect "点「翻译」：一句话和说明书一起换成中文，墙上那句也换，名字不翻" "$D.text('.project-detail-line').startsWith('译文：') && $D.heads('h2')[0] === '译文：Why tidepool' \
  && $D.name() === 'tidepool' && $D.card('tidepool')?.querySelector('.project-line').textContent.startsWith('译文：') \
  && $D.translate().textContent === '显示原文' \
  || JSON.stringify([$D.text('.project-detail-line'), $D.heads('h2')[0], $D.translate()?.textContent])"
ab eval "$D.scroller().scrollTop = 0; $D.link('Install').click()" >/dev/null
expect "译文里点「Install」还跳得到那一节（防：小标题翻成中文以后页内的链接全点不动）" "$D.under('译文：Install')"
ab eval "$D.translate().click()" >/dev/null
expect "「显示原文」：换回外文" "$D.heads('h2')[0] === 'Why tidepool' && !$D.text('.project-detail-line').startsWith('译文') \
  && $D.translate().textContent === '显示译文' || $D.translate()?.textContent"
no_page_errors "GitHub：说明书"
fi

if section 3 放大读; then
open_wall
ab eval "$D.open('lens-ocr')" >/dev/null
expect "几万字的说明书全画出来了" "$S.detail() === 'split' && !$S.animating() && $D.text('.project-readme').length > 50000 && $D.heads('h2').length === 120 \
  || $D.heads('h2').length"
ab eval "$D.press('铺满窗口阅读')" >/dev/null
expect "放大：铺满整个窗口，正文在中间，左边是目录" "$S.detail() === 'full' && !$S.animating() && !!$S.\$('.toc-side') && (() => { const b = $D.box($D.d('.project-detail')); \
  return $D.near(b.x + b.w / 2, innerWidth / 2) && $D.near(b.w, $S.px('--detail-media-w')) && $D.box($S.\$('.toc-side')).right < b.x; })()"
check "目录第一条是项目名，下面是说明书的一节一节" "$S.\$\$('.toc-side .toc-link').length === 121 && $S.\$\$('.toc-side .toc-link')[0].textContent === 'lens-ocr' \
  && $D.lit() === 'lens-ocr' || $D.lit()"
ab eval "$D.toc('Part 60').click()" >/dev/null
expect "点目录里的一节：滑过去停在标题条下面，目录亮的是它" "$D.under('Part 60') && $D.lit() === 'Part 60' || $D.lit()"
ab eval "window.__y = $D.box($D.head('Part 60')).y; $S.hit('Escape')" >/dev/null
expect "Esc 缩回来：还是右边那一栏，墙在" "$S.detail() === 'split' && !$S.animating() && $D.name() === 'lens-ocr' && !!$D.card('lens-ocr')"
# 连着点四下：放大、缩回、放大、缩回，最后停在分两栏
ab eval "(async () => { window.__pane = $D.box($S.\$('.detail-pane')).x; for (let n = 0; n < 4; n++) { $D.dd('.tb button')[1].click(); \
  await new Promise((done) => setTimeout(done, 130)); } })()" >/dev/null
expect "放大、缩回中途连着点：停下来还是原来那两栏，不留半截（防：点快了卡在一半）" "$S.detail() === 'split' && !$S.animating() && $D.box($S.\$('.detail-pane')).x === window.__pane \
  && $S.\$\$('.detail-ghost').length === 0 && $D.near($D.box($D.d('.project-detail-cover img')).w, $D.box($D.d('.project-detail')).w)"
# 窗口窄：一次只显示一栏
ab set viewport 520 700 >/dev/null
expect "最窄的窗口：项目铺满，封面 2:1、不出横滚条" "$S.detail() === 'overlay' && !$S.animating() && (() => { const b = $D.box($D.d('.project-detail-cover img')); \
  return $D.near(b.w / b.h, 2, 0.01) && b.x >= 0 && b.right <= 520 && $D.scroller().scrollWidth <= $D.scroller().clientWidth; })()"
ab set viewport 1440 900 >/dev/null
no_page_errors "GitHub：放大读"
fi
