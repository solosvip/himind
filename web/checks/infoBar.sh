# 网页检查：详情最底下那一条「我记的」（界面整理第 03 张；browserCheck.sh 拼进来跑，自己开页）：分类、为什么收、复制路径、在访达中显示，
# 一直钉在这一栏最底下，窗口多窄都是一行。放进移出分类在 categories.sh、原因在 reasons.sh、复制路径在 copyPath.sh，这里查摆法。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__bar = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  const body = () => S.$('.detail-pane .detail-body:not(.detail-ghost)');
  const bar = () => body()?.querySelector('.info-bar') ?? null;
  const scroller = () => body().querySelector('.scroller');
  const box = (el) => el.getBoundingClientRect();
  const mid = (el) => (box(el).top + box(el).bottom) / 2;
  const group = (row) => bar().querySelector('.info-bar-group[data-row="' + row + '"]');
  // 看得见的几样从左到右：每格的名字、「＋」、右边几颗
  const parts = () => [...bar().querySelectorAll('.info-bar-k, .info-bar-tags, .info-bar-group > button, .info-bar-acts > button')];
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
  return { body, bar, scroller, box, mid, group, parts, oneLine, open, toast, item: (id) => F().items.find((one) => one.id === id) };
})();
JS
)" >/dev/null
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
expect "关掉详情：提示条的位置回到右下角（防：底下空着一截，提示条悬在半空）" "!$S.\$('.detail-pane .info-bar') && getComputedStyle($S.\$('.toasts')).bottom === '24px'"
no_page_errors "详情最底下那一条"
ab set viewport 1280 800 >/dev/null
