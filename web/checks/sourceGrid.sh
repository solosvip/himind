# 网页检查：侧栏最上面那几格来源（browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S；界面整理第 04 张）。
# 一排四格、图标在上名字在下、格子和下面各行两边对齐；没收过东西的来源不占格；条数、快捷键在悬停说明里；
# 下面分类的数字平时收着，鼠标、键盘到了这一栏才出来。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all&photos=3"
ab eval "$(cat <<'JS'
window.__sg = (() => {
  const S = window.__shell, $ = S.$, $$ = S.$$;
  const cells = () => $$('.sb-sources .sb-source');
  const cell = (id) => $(`.sb-source[data-source="${id}"]`);
  const rect = (el) => el.getBoundingClientRect();
  const near = (a, b) => Math.abs(a - b) <= 0.5;
  // 一排一排的：顶边一样高的算一排
  const lines = () => {
    const out = [];
    for (const one of cells()) {
      const last = out.at(-1);
      if (last && near(rect(last[0]).top, rect(one).top)) last.push(one);
      else out.push([one]);
    }
    return out;
  };
  const name = (one) => one.querySelector('.sb-source-name');
  const icon = (one) => one.querySelector('svg');
  // 数字看不看得见
  const seen = (row) => getComputedStyle(row.querySelector('.nav-row-count')).opacity;
  const quiet = () => $$('.sb-scope .nav-row').filter((r) => r.querySelector('.nav-row-count') && !['', '尚未归类'].includes(r.dataset.scope)
  && !r.hasAttribute('aria-current'));
  const at = (el) => `${Math.round(rect(el).left + rect(el).width / 2)} ${Math.round(rect(el).top + rect(el).height / 2)}`;
  return { cells, cell, rect, near, lines, name, icon, seen, quiet, at };
})();
true
JS
)" >/dev/null
G=window.__sg

expect "收过的来源都在，一格一个（来源名单等计数回来才画全）" "$G.cells().length > 8 && $G.cells().length === $S.sources().length && !!$G.cell('image')"
check "一排四格，最后一排剩几个放几个（防：名单一长，侧栏上半截全是来源）" "$G.lines().slice(0, -1).every((l) => l.length === 4) \
  && $G.lines().at(-1).length === $G.cells().length - 4 * ($G.lines().length - 1)"
check "格子一样大，左右和下面「全部」那一行对齐（防：格子比行宽一截、窄一截，看着歪）" "(() => { \
  const row = $G.rect($S.scopeRow('')), all = $G.cells().map($G.rect), first = $G.lines()[0]; \
  return all.every((r) => $G.near(r.width, all[0].width) && $G.near(r.height, $S.px('--h-source'))) \
    && $G.near($G.rect(first[0]).left, row.left) && $G.near($G.rect(first[3]).right, row.right); })()"
check "同一排的图标中线、名字顶边各在一条线上，都居中（防：图标高矮不一，名字跟着高高低低）" "$G.lines().every((l) => l.every((one) => { \
  const c = $G.rect(one), n = $G.rect($G.name(one)), i = $G.rect($G.icon(one)), n0 = $G.rect($G.name(l[0])), i0 = $G.rect($G.icon(l[0])); \
  return $G.near(n.top, n0.top) && $G.near(i.top + i.height / 2, i0.top + i0.height / 2) \
    && $G.near(n.left + n.width / 2, c.left + c.width / 2) && $G.near(i.left + i.width / 2, c.left + c.width / 2); }))"
check "名字写得下，没有省略号（防：「Instagram」「哔哩哔哩」被截掉）" "$G.cells().every((one) => $G.name(one).scrollWidth <= $G.name(one).clientWidth)"
check "读屏念得到名字和几条，只有正看着的那一格标着「当前」" "$G.cells().every((one) => /^.+，\\d+ 条\$/.test(one.getAttribute('aria-label'))) \
  && $G.cells().filter((one) => one.getAttribute('aria-current') === 'page').map((one) => one.dataset.source).join() === 'x'"
check "悬停说明写着「公众号 · 几条」，⌘6 跟在后面（防：格子上没有数字，也没处看）" "(() => { const one = $G.cell('wechat'); \
  return one.dataset.tip === '公众号 · ' + one.dataset.count + ' 条' && one.dataset.tipKey === '⌘6' && Number(one.dataset.count) > 0; })()"

# —— 分类那几行的数字：平时收着
ab mouse move 1200 600 >/dev/null
expect "鼠标不在侧栏：分类的数字收着，「全部」和正看着的那一行一直在（防：一列数字密密麻麻）" "$G.quiet().length > 0 && $G.quiet().every((r) => $G.seen(r) === '0') && $G.seen($S.scopeRow('')) === '1'"
at=$(ab eval "$G.at($G.quiet()[0])")
at=${at//\"/}
ab mouse move ${at% *} ${at#* } >/dev/null
expect "鼠标到了分类那一栏：数字都出来（防：想看哪个分类几条，看不到）" "$G.quiet().every((r) => $G.seen(r) === '1')"
ab mouse move 1200 600 >/dev/null
expect "鼠标走开：又收着" "$G.quiet().every((r) => $G.seen(r) === '0')"

# —— 点、键盘
ab eval "$G.cell('wechat').click()" >/dev/null
expect "点「公众号」：列表换成公众号的，这一格是选中的灰块，X 那格不是了" "$S.title().startsWith('全部文章') && $G.cell('wechat').getAttribute('aria-current') === 'page' \
  && !$G.cell('x').hasAttribute('aria-current')"
ab eval "$G.cell('x').focus()" >/dev/null
ab press Enter >/dev/null
expect "用键盘：停在 X 那一格按回车就去 X" "$S.title() === '全部推文' && $G.cell('x').getAttribute('aria-current') === 'page'"
no_page_errors "来源四格（都有）"

# —— 只收过 X：没收过的不占格
open_shell ""
expect "没收过东西的来源不占空格子，剩下的从左边排起（防：留着一排空位）" "(() => { const all = [...document.querySelectorAll('.sb-sources > *')]; \
  return all.length > 0 && all.length === $S.sources().length && all.every((one) => one.matches('.sb-source')) \
    && Math.abs(all[0].getBoundingClientRect().left - $S.scopeRow('').getBoundingClientRect().left) <= 0.5; })()"
no_page_errors "来源四格（只有几个）"
