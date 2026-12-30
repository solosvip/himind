# 网页检查：详情最底下那一条「我记的」（界面整理第 03 张；browserCheck.sh 拼进来跑，自己开页）：分类、为什么收、复制路径、在访达中显示，
# 一直钉在这一栏最底下，窗口多窄都是一行。放进移出分类在 categories.sh、原因在 reasons.sh、复制路径在 copyPath.sh，这里查摆法。
# 每个 ✓ 后面写着它防什么问题。
bar_tools=$(cat <<'JS'
window.__bar = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  const body = () => S.$('.detail-pane .detail-body:not(.detail-ghost)');
  const bar = () => body()?.querySelector('.info-bar') ?? null;
  const scroller = () => body().querySelector('.scroller');
  const box = (el) => el.getBoundingClientRect();
  const mid = (el) => (box(el).top + box(el).bottom) / 2;
  const group = (row) => bar().querySelector('.info-bar-group[data-row="' + row + '"]');
  // 看得见的几样从左到右：每格的名字、「＋」、总评、右边几颗
  const parts = () => [...bar().querySelectorAll('.info-bar-k, .info-bar-tags, .info-bar-group > button, .info-bar-verdict, .info-bar-acts > button')]
    .filter((el) => el.getClientRects().length > 0);
  // 一行、不出这一栏、谁也不压着谁。右边几颗按钮的圆比图标大出一圈，那一圈让到栏外，图标才对着正文的右边线：最后一颗量图标
  const oneLine = () => {
    const all = parts(), edge = box(bar());
    const bad = all.filter((el, k) => Math.abs(mid(el) - mid(bar())) > 1 || box(el).left < edge.left - 0.5 || box(el.closest('.info-bar-acts')
  ? el.querySelector('.icon') : el).right > edge.right + 1.5
      || (k > 0 && box(el).left < box(all[k - 1]).right - 0.5));
    return bad.length === 0 || JSON.stringify(bad.map((el) => [el.className, Math.round(box(el).left), Math.round(box(el).right)]));
  };
  const open = (source) => { S.$('.sb-nav [data-source="' + source + '"]').click(); return true; };
  const toast = () => S.$('.toast:not([data-leaving])');
  // 查证的总评现在画成哪样：写出来的几个字、一片叶子、没有
  const verdict = () => parts().flatMap((el) => {
    if (el.matches('.info-bar-verdict')) return [el.textContent];
    return el.dataset.act === 'verdict' ? ['叶子：' + el.getAttribute('aria-label')] : [];
  }).join() || '没有';
  /** 标签那两格、总评都至少露着这么宽 */
  const seen = () => box(bar().querySelector('.info-bar-verdict')).width >= 90
    && ['categories', 'reasons'].every((row) => box(group(row).querySelector('.info-bar-tags')).width >= 60);
  return { body, bar, scroller, box, mid, group, parts, oneLine, open, toast, verdict, seen, item: (id) => F().items.find((one) => one.id === id) };
})();
JS
)
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$bar_tools" >/dev/null
B=window.__bar
expect "打开第一条，最底下有一条：分类、为什么收、复制路径、在访达中显示" "$B.bar()?.getAttribute('aria-label') === '我记的' \
  && $B.parts().filter((el) => el.className === 'info-bar-k').map((el) => el.textContent).join() === '分类,为什么收' \
  && ['copy', 'reveal'].every((act) => !!$B.bar().querySelector('[data-act=' + act + ']'))"
check "一行摆得下，谁也不压着谁" "$B.oneLine()"
check "两头和正文对齐（防：底下这一条自己一套边距，和上面错开）" "(() => { const t = $B.box($B.body().querySelector('.tweet-detail-text')), b = $B.box($B.bar()); \
  return Math.abs(b.left - t.left) <= 0.5 && Math.abs(b.right - t.right) <= 0.5 || JSON.stringify([b.left, t.left, b.right, t.right]); })()"
ab eval "$B.scroller().scrollTop = 1e6; true" >/dev/null
expect "正文滚到底，它还贴着窗口底，最后一段停在它上面（防：最后几行被它盖着，怎么滚都看不到）" "Math.abs($B.box($B.bar()).bottom - innerHeight) <= 0.5 \
  && $B.scroller().scrollTop + $B.scroller().clientHeight >= $B.scroller().scrollHeight - 1 && $B.box($B.scroller()).bottom <= $B.box($B.bar()).top + 0.5"
# 竖线旁那一块从工具栏一直到底下这一条，线是它下沿的影子（shell.css 的 .divider::after）
check "上沿那条细线接到列表和详情中间的竖线上（防：差着几像素，断开一截）" "(() => { const d = $S.\$('.divider'), s = getComputedStyle(d, '::after'), b = $B.box(d), \
  foot = $B.box($B.body().querySelector('.pane-foot')); return s.content !== 'none' && parseFloat(s.left) === b.width / 2 && parseFloat(s.right) === 0 \
  && s.boxShadow !== 'none' && Math.abs(b.bottom - parseFloat(s.bottom) - foot.top) <= 0.5 \
  || JSON.stringify([s.content, s.left, s.right, s.bottom, s.boxShadow, foot.top]); })()"
ab eval "$B.bar().querySelector('[data-act=copy]').click()" >/dev/null
expect "点复制路径：提示条在这一条上面（防：提示条盖住底下的按钮，要等它走了才点得到）" "!!$B.toast() && $B.box($B.toast()).bottom <= $B.box($B.bar()).top \
  && $B.toast().getAnimations().every((one) => one.playState === 'finished')"

# —— 放不下的时候：标签在自己那一格里左右滑，「＋」一直看得见
ab eval "(() => { const f = window.__fakeShell, one = f.items.find((it) => it.id === Number($S.selected().dataset.itemId)); \
  f.mark([one.id], { categories: f.categories.map((c) => c.id), reasons: [1, 2, 3, 4, 5] }); return true; })()" >/dev/null
expect "没查证过的，右边不多出东西（防：没核对过的也长一片叶子）" "$B.verdict() === '没有'"
expect "放进好几个分类、记了好几个原因：还是一行，几颗「＋」和右边的按钮都看得见（防：标签把按钮挤出窗口、折成两行）" "$B.group('categories').querySelectorAll('.tag').length >= 4 \
  && $B.group('reasons').querySelectorAll('.tag').length === 5 && $B.oneLine() === true && Math.abs($B.box($B.bar()).height - $S.px('--h-foot')) <= 1"
check "放不下的那一格能左右滑，不是截掉就没了" "(() => { const t = $B.group('categories').querySelector('.info-bar-tags'); \
  if (t.scrollWidth <= t.clientWidth) return false; t.scrollLeft = 1e4; return t.scrollLeft > 0; })()"
ab set viewport 960 700 >/dev/null
expect "窗口缩小，还是一行、两格都露着标签（防：分类多的时候把「为什么收」挤没了）" "$B.oneLine() === true && ['categories', \
  'reasons'].every((row) => $B.box($B.group(row).querySelector('.info-bar-tags')).width >= 40)"
ab set viewport 1440 900 >/dev/null

# —— 换个来源、关掉
for source in wechat xhs douyin web file; do
  ab eval "$B.open('$source')" >/dev/null
  expect "$source 的详情也有这一条，摆成一行、贴着窗口底（防：只有推文有，别的地方找不到分类）" "$S.\$('.sb-nav [data-source=$source]').getAttribute('aria-current') !== null && !!$B.bar() \
  && $B.oneLine() === true && Math.abs($B.box($B.bar()).bottom - innerHeight) <= 0.5"
done
ab press Escape >/dev/null
expect "关掉详情：提示条不再让着这一条，只让开底下的框（防：底下空着一截，提示条悬在半空）" "(() => { const at = getComputedStyle($S.\$('.toasts')).bottom;
  return !$S.\$('.detail-pane .info-bar') && at === innerHeight - $B.box($S.\$('.askbar')).top + $S.px('--sp-12') + 'px' || at; })()"
no_page_errors "详情最底下那一条"

# —— 查证过的（知识库第 13 张）：右边多一句总评，点了看它的原文哪句能信。地方够就写出来，不够只留一片叶子
ab set viewport 1728 900 >/dev/null
open_shell "?sources=all&kbpage=whole"
ab eval "$bar_tools" >/dev/null
expect "查证过的：右边写着总评，还是一行，谁也不压着谁（防：核对完了，看这条收藏时不知道）" "($B.verdict() === '大意可信，水温那句别照搬' && $B.oneLine() === true) || $B.verdict() + $B.oneLine()"
ab eval "(() => { const f = window.__fakeShell, one = f.items.find((it) => it.id === Number($S.selected().dataset.itemId)); \
  f.mark([one.id], { categories: f.categories.map((c) => c.id), reasons: [1, 2, 3, 4, 5] }); return true; })()" >/dev/null
expect "分类、原因都很多：总评先让，几格都还露着，谁也不压着谁（防：「＋」叠到总评上）" "($B.group('reasons').querySelectorAll('.tag').length === 5 && $B.oneLine() === true \
  && $B.seen()) || $B.oneLine()"
ab set viewport 1440 900 >/dev/null
expect "详情窄一点：只留一片叶子，指着它写总评，标签再多也不压着它（防：半句话夹在中间；「＋」叠到叶子上）" \
  "($B.verdict() === '叶子：查证：大意可信，水温那句别照搬' && $B.oneLine() === true) || $B.verdict() + $B.oneLine()"
ab eval "$B.bar().querySelector('[data-act=verdict]').click()" >/dev/null
expect "点它：去看这条的原文，哪句能信（防：只有一句总评，不知道是哪句靠不住）" "$S.\$('.or-sheet') && $S.\$('.tp-art h1').textContent === '大意可信，水温那句别照搬'"
ab eval "$S.\$('.list-pane .tb button[aria-label^=返回]').click()" >/dev/null
expect "按「返回」：还开着刚才那一条（防：回来详情关了，要重新找）" "$B.verdict().startsWith('叶子')"
no_page_errors "详情最底下那一条，查证过的"
ab set viewport 1280 800 >/dev/null
