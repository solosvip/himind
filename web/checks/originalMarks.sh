# 网页检查：从搜索结果点开公众号、普通网页，原版里搜到的词标黄、滚到头一处（browserCheck.sh 拼进来跑，自己开页）。
# 原版装在单独的框里，窗口这边的标黄进不去：外面说要标哪几处，框里那一段标好、说出在哪（original-page 的 frameMarks.ts），
# 外面在那一块放一个看不见的记号（useFrameMarks.tsx），详情照它滚过去。检查里的假原版和窗口同源、看得到框里面。
# 从知识库点一句原话过来的在 knowledgeWalk.sh；真的框是另一个来源，在全链路的「公众号」那一段看。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__om = (() => {
  const S = window.__shell, F = window.__fakeShell;
  // 一篇公众号、一个网页，摘要里写上要搜的那几个词，搜得到它们；假原版里「12」「20」各只有一处，都不在头一屏
  const [article] = F.items.filter((one) => one.source === 'wechat' && !one.trashed);
  const [page] = F.items.filter((one) => one.source === 'web' && !one.trashed);
  article.lead = '说到第 12 段，也说到第 20 段';
  page.lead = '说到最后一段';
  for (const one of [article, page]) F.articles.set(one.id, { ...F.articles.get(one.id), original: true });
  const body = () => S.$('.detail-pane .detail-body:not(.detail-ghost)');
  const frame = () => body()?.querySelector('iframe');
  const doc = () => frame()?.contentDocument;
  const marks = () => [...(frame()?.contentWindow.CSS.highlights.get('himind-mark') ?? [])];
  const words = () => marks().map(String).join();
  const color = () => frame().contentWindow.getComputedStyle(doc().body, '::highlight(himind-mark)').backgroundColor;
  const spot = () => body()?.querySelector('[data-mark-spot]')?.getBoundingClientRect();
  const scroller = () => frame().closest('.scroller');
  // 记号正好盖在框里头一处上（老网站整个缩小着，照缩小的算）
  const covers = () => {
    const at = spot(), box = frame().getBoundingClientRect(), k = box.width / frame().clientWidth, one = marks()[0]?.getBoundingClientRect();
    const off = at && one ? [box.left + one.left * k - at.left, box.top + one.top * k - at.top, one.width * k - at.width, one.height * k - at.height] : null;
    return !!off && (off.every((n) => Math.abs(n) <= 1) || JSON.stringify(off));
  };
  // 在眼前：工具栏下面、最底下那一条上面
  const seen = () => { const at = spot(), end = body()?.querySelector('.info-bar')?.getBoundingClientRect().top;
    return !!at && (at.top >= S.px('--pane-top') && at.bottom <= end || JSON.stringify([at.top, at.bottom, end])); };
  const find = () => window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyF', key: 'f', metaKey: true, bubbles: true, cancelable: true }));
  const input = () => S.$('.search-panel .search-input');
  const type = (text) => { Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input(), text);
    input().dispatchEvent(new Event('input', { bubbles: true })); };
  const go = () => input().dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }));
  return { article, page, body, frame, doc, words, color, spot, scroller, covers, seen, find, input, type, go };
})();
JS
)" >/dev/null
O=window.__om
# 在这个来源里搜一个词，等结果出来（只有那一条），点开它
search_for() {
  ab eval "$O.find()" >/dev/null
  ab wait --fn "!!$O.input()" >/dev/null 2>&1 || true
  ab eval "$O.type('$1')" >/dev/null
  ab eval "$O.go()" >/dev/null
  expect "搜「$1」：搜到那一条（检查自己的准备）" "$S.title() === '搜索「$1」' && $S.selected()?.dataset.itemId === String($2.id)"
}

# —— 公众号
ab eval "$S.\$('.sb-nav [data-source=wechat]').click()" >/dev/null
expect "公众号的列表出来了" "$S.title() === '全部文章' && !!$S.selected()"
search_for 12 $O.article
expect "公众号的原版里搜到的词标黄，和窗口里标的一个颜色（防：原版装在单独的框里，标黄进不去，不知道为什么搜到这一篇）" \
  "$O.words() === '12' && ($O.color() === 'rgba(255, 204, 0, 0.4)' || $O.color())"
expect "滚到眼前（防：标了却在下面，要自己从头翻）" "$O.seen() === true && $O.scroller().scrollTop > 0 || String($O.seen())"
check "外面记的那一块正好盖在那个词上（防：照错的地方滚）" "$O.covers()"

# 接着换一个词搜：同一篇开着，前面有一张图还没到齐。
# 换的那一下详情会乱排一两帧，框里照上一个词、那一瞬的宽又说了一回，照它滚就滚到一万多像素下面去了；现在回话对得上第几回、对得上宽才作数
ab eval "(() => { const image = $O.doc().images[0]; Object.defineProperty(image, 'complete', { value: false, configurable: true });
  window.__omImage = image; $O.scroller().scrollTop = 0; })()" >/dev/null
search_for 20 $O.article
ab eval "$O.scroller().scrollTop = 0" >/dev/null
sleep 0.5
check "前面的图还没到齐：黄的已经标上，先不滚（防：图一到，那一处又被顶到看不见的地方）" \
  "$O.words() === '20' && !$O.spot() && !!$O.body().querySelector('[data-mark-late]') && $O.scroller().scrollTop === 0"
ab eval "(() => { delete window.__omImage.complete; window.__omImage.dispatchEvent(new Event('load')); })()" >/dev/null
expect "图到齐了：滚过去（防：一直等着不滚）" "$O.seen() === true && $O.covers() === true || String($O.seen())"

# 自己滚回去看上面的：原版的高再变，也不拽下来
ab eval "$O.scroller().dispatchEvent(new WheelEvent('wheel', { bubbles: true })); $O.scroller().scrollTop = 0; \
  $O.doc().querySelector('#js_content p').style.setProperty('margin-top', '120px')" >/dev/null
expect "上面的东西变高、那个词往下挪：记的那一块跟着挪" "$O.covers()"
check "……详情停在自己滚到的地方（防：看着看着被拽走）" "$O.scroller().scrollTop === 0"
go_back() { ab eval "$S.\$('.list-pane [aria-label^=\"返回 \"]').click()" >/dev/null; }
go_back
expect "退回上一次搜的词：标的、滚到的都换回它（防：标着后一个词）" "$S.title() === '搜索「12」' && $O.words() === '12' && ($O.seen() === true || String($O.seen()))"
go_back
expect "不搜了：黄的也去掉（防：还留着）" "$S.title() === '全部文章' && $O.words() === '' && !$O.spot()"

# —— 普通网页：比详情宽，整个缩小着
ab eval "$S.\$('.sb-nav [data-source=web]').click()" >/dev/null
expect "网页的列表出来了" "$S.title() === '全部网页' && !!$S.selected()"
search_for 最后一段 $O.page
expect "网页的原版里也标黄、滚到眼前" "$O.words() === '最后一段' && ($O.seen() === true && $O.scroller().scrollTop > 0 || String($O.seen()))"
check "整个缩小着，记的那一块照缩小的算、正好盖在那几个字上（防：照没缩小时的算，滚过了头）" \
  "$O.frame().getBoundingClientRect().width < $O.frame().clientWidth && $O.covers()"
no_page_errors "原版里标黄"
