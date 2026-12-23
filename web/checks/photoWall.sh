# 网页检查：拖进来的图片那一栏（电脑上的文件第 02 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 图片墙：只有图、原图比例不裁，特别扁的垫到能点的高，横竖一样的间距，不叠；点开右边是图、标题是文件名、没有作者那一行，点图看大图；
# 搜索结果里多一行文件名；几千张只画看得见的那些。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all&photos=40"
ab eval "$(cat <<'JS'
window.__pw = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const items = () => F.items.filter((one) => one.source === 'image');
  const cards = () => S.$$('.photo-card');
  const frame = (card) => card.querySelector('.photo-card-img');
  const item = (card) => F.items.find((one) => one.id === Number(card.dataset.itemId));
  // 画出来的高和照原图比例该有的高差多少（太扁的垫到 photo-min-h）
  const ratios = () => cards().map((card) => {
    const r = frame(card).getBoundingClientRect(), media = item(card).media[0];
    return Math.round((r.height - Math.max(S.px('--photo-min-h'), r.width * media.height / media.width)) * 10) / 10;
  });
  // 同一列上下两张图之间、同一行左右两张图之间隔多远
  const gaps = () => {
    const boxes = cards().map((card) => frame(card).getBoundingClientRect());
    const columns = [...new Set(boxes.map((b) => Math.round(b.left)))].sort((a, b) => a - b);
    const down = [], across = [];
    for (const left of columns) {
      const one = boxes.filter((b) => Math.round(b.left) === left).sort((a, b) => a.top - b.top);
      for (let i = 1; i < one.length; i++) down.push(Math.round((one[i].top - one[i - 1].bottom) * 10) / 10);
    }
    for (let i = 1; i < columns.length; i++) across.push(columns[i] - columns[i - 1] - Math.round(boxes[0].width));
    return { columns: columns.length, down: [...new Set(down)], across: [...new Set(across)] };
  };
  const detail = () => S.$('.detail-pane .detail-body:not(.detail-ghost) .note-detail');
  return { items, cards, frame, item, ratios, gaps, detail };
})();
JS
)" >/dev/null
P=window.__pw
ab eval "$S.\$('.sb-nav [data-source=\"image\"]').click()" >/dev/null
expect "侧栏「图片」点进去是图片墙，卡片上只有图，没有标题、作者那两行（防：照图文卡片画）" \
  "$P.cards().length > 4 && !$S.\$('.photo-card .card-title, .photo-card .card-meta') || String($P.cards().length)"
expect "每张按原图比例、不裁，特别扁的垫到能点的高（防：长图被裁、全景扁成一条线点不着）" \
  "(() => { const off = $P.ratios(); return off.every((n) => Math.abs(n) <= 1) || JSON.stringify(off); })()"
expect "横竖一样的间距 16，上下不叠（防：上下隔得比左右宽、估的高和画出来的不一样叠在一起）" \
  "(() => { const g = $P.gaps(), near = (list) => list.every((n) => Math.abs(n - 16) <= 1); \
    return g.columns >= 2 && near(g.down) && near(g.across) || JSON.stringify(g); })()"
expect "每张图都正好一列宽（防：扁图垫了最小高以后照比例撑宽，压到隔壁那一列）" \
  "(() => { const wide = (el) => el.getBoundingClientRect().width; const off = $P.cards().map((c) => Math.round((wide($P.frame(c)) - wide(c)) * 10) / 10); \
    return off.every((n) => Math.abs(n) <= 1) || JSON.stringify(off.filter((n) => Math.abs(n) > 1)); })()"
expect "右上角和别的图墙同一套：标星、放进分类、更多平时藏着，标过星的角上一颗小金星（防：图片墙只有一颗星，放进分类要绕到右键）" "$P.cards().every((card) => { \
  const acts = card.querySelector('.card-acts'), starred = $P.item(card).starred, star = !!card.querySelector('.card-star'); \
  const said = [...acts.querySelectorAll('.row-button')].map((one) => one.getAttribute('aria-label')).join('|'); \
  return getComputedStyle(acts).opacity === '0' && star === starred && said === (starred ? '取消标星' : '标星') + '|放进分类|更多'; })"
expect "动图左下角写 GIF，别的不写" \
  "$P.cards().every((card) => !!card.querySelector('.photo-card-tag') === $P.item(card).lead.endsWith('.gif'))"

# —— 点开
ab eval "$P.first = $P.cards()[0]; $P.first.click()" >/dev/null
expect "点一张：右边开详情，大标题是文件名，没有作者那一行（防：空头像、空名字占一行）" \
  "$P.detail()?.querySelector('.note-title')?.textContent === $P.item($P.first).lead && !$P.detail().querySelector('.note-author') \
  || JSON.stringify([!!$P.detail(), $P.detail()?.querySelector('.note-title')?.textContent])"
expect "详情里的图是原图的比例" \
  "(() => { const img = $P.detail()?.querySelector('img'), media = $P.item($P.first).media[0]; if (!img) return 'no img'; \
    const r = img.getBoundingClientRect(); \
    return Math.abs(r.width / r.height - media.width / media.height) < 0.02 || JSON.stringify([r.width, r.height, media.width, media.height]); })()"
ab eval "$P.detail().querySelector('.note-zoom').click()" >/dev/null
expect "点图：看大图打开" "!!$S.\$('.qv')"
ab press Escape >/dev/null
expect "Esc 关掉看大图，详情还开着" "!$S.\$('.qv') && $S.detail() === 'split'"

# —— 几千张
open_shell "?sources=all&photos=3000"
ab eval "$S.\$('.sb-nav [data-source=\"image\"]').click()" >/dev/null
expect "三千张：页面上只有看得见的那些卡片（防：全画出来，滚起来卡）" \
  "(() => { const n = $S.\$\$('.photo-card').length; return n > 4 && n < 80 || String(n); })()"
ab eval "(() => { const s = $S.\$('.list-pane .scroller'); s.scrollTop = s.scrollHeight; })()" >/dev/null
expect "滚到最底：最后那几张画出来，还是只有那么些" \
  "(() => { const n = $S.\$\$('.photo-card').length; const last = $S.\$\$('.photo-card').some((c) => Number(c.getAttribute('aria-posinset')) === 3000); \
    return last && n < 80 || JSON.stringify([n, last]); })()"
# 跳到底的同一下墙又重画一回（点第一张的星）：滚动事件还没报上来，墙不能照跳之前记的那张钉回去（CI 上这样停在过顶上）
ab eval "$S.\$('.list-pane .scroller').scrollTop = 0" >/dev/null
expect "滚回最顶：第一张画出来" "$S.\$\$('.photo-card').some((c) => c.getAttribute('aria-posinset') === '1')"
ab eval "(() => { const s = $S.\$('.list-pane .scroller'), star = $S.\$('.photo-card .card-acts .row-button'); \
  s.scrollTop = s.scrollHeight; star.click(); })()" >/dev/null
expect "跳到底的同时墙重画一回：停在底下，不被拽回顶上（防：按跳之前记的位置钉回去）" \
  "$S.\$\$('.photo-card').some((c) => c.getAttribute('aria-posinset') === '3000') || String($S.\$('.list-pane .scroller').scrollTop)"
no_page_errors "图片墙"
