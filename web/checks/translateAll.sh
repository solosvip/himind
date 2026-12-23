# 网页检查：评论区的「全部翻译」（browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S；Reddit这条线第 09 张）。
# 编一条推文：第一条英文，评论 8 条外文（一条是作者补充、一条带引用）、1 条中文，看：评论区顶上出「全部翻译」；点了照评论区的先后几条一组要
# （part 是 comments:编号,…，一组最多 5 条，同时两组），在翻的那几条各自写「正在翻译」，按钮写「翻译中 几/几」；翻好一组换一组；
# 中文的、第一条不交；翻完按钮切「全部显示原文」「全部显示译文」；翻着时再点停下；一组没翻成停下、按钮变「重试全部翻译」。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__ta = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const post = (it, id, handle, text, extra = {}) => ({ id, url: `https://x.com/${handle}/status/${id}`, author_handle: handle, author_name: handle,
      text, published_at: it.published_at, media: [], quote: [], ...extra });
  const foreign = (it, id, handle, text, extra = {}) => post(it, id, handle, text, { translatable: true, ...extra });
  // many：再多 5 条外文评论（12 条外文，分 5、5、2 三组；同时只翻两组，第三组等着，看「停下」用）
  const ids = (many) => ['k1', 'k2', 'k3', 'k4', 'k5', 'k6', ...(many ? ['k7', 'k8', 'k9', 'k10', 'k11'] : [])];
  const conversation = (it, many = false) => ({
    id: it.id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/内容.md',
    root: foreign(it, 'r', it.author_handle, 'Hello world from the author'),
    thread: [],
    comments: [
      { post: foreign(it, 'a', it.author_handle, 'Author adds a note'), by_author: true, replies: [] },
      { post: foreign(it, 'k1', 'bob', 'First reply from bob', { quote: [foreign(it, 'kq', 'erin', 'A quoted line')] }), by_author: false,
        replies: [{ post: foreign(it, 'k2', 'dan', 'Nested reply from dan'), by_author: false, replies: [] }] },
      { post: post(it, 'c', 'carol', '中文的评论'), by_author: false, replies: [] },
      ...ids(many).slice(2).map((id, k) => ({ post: foreign(it, id, 'user' + k, 'Plain reply number ' + (k + 3)), by_author: false, replies: [] })),
    ],
  });
  const comments = (many = false) => ['a', ...ids(many)];
  const at = (id) => $(`.detail-pane [data-post-id="${id}"]`);
  const state = (id) => at(id)?.querySelector('.td-translate')?.dataset.translate ?? null;
  const text = (id) => at(id)?.querySelector('.tw-text')?.textContent ?? null;
  const all = () => $('.detail-pane .replies-translate');
  const label = () => all()?.textContent ?? null;
  const parts = () => F().translate.parts.slice();
  const toasts = () => $$('.toast:not([data-leaving]) .toast-message').map((t) => t.textContent);
  return { conversation, comments, state, text, all, label, parts, toasts };
})();
JS
)" >/dev/null
T=window.__ta
first="window.__fakeShell.items[0]"
ab eval "window.__fakeShell.ai.uses = { translate: 'm00000001' }; window.__fakeShell.setDetail($first.id, $T.conversation($first));
    $S.rows()[0].click()" >/dev/null
expect "打开一条外文评论多的推文：评论区顶上第一颗是「全部翻译」（防：评论只能一条条点）" \
  "$T.label() === '全部翻译' && $S.\$('.detail-pane .replies-acts button') === $T.all() && $T.state('k6') === 'idle'"

# 先压着不回（held），看清翻的时候的样子再放开
ab eval "window.__fakeShell.translate.held = true; $T.all().click(); true" >/dev/null
expect "点「全部翻译」：同时要两组，照评论区的先后、一组最多 5 条；中文的、第一条不交（防：一回交全部、等很久才换；中文的也交给模型）" \
  "JSON.stringify($T.parts()) === JSON.stringify(['comments:a,k1,k2,k3,k4', 'comments:k5,k6'])"
check "按钮写「翻译中 0/7」、前面一颗呼吸的点，悬停说「停止翻译」；在翻的评论各自写「正在翻译」（防：看不出翻到哪了）" \
  "$T.label() === '翻译中 0/7' && !!$T.all().querySelector('.status-dot[data-state=running]') && $T.all().dataset.tip === '停止翻译' \
   && $T.comments().every((id) => $T.state(id) === 'running') && $T.state('c') === null"
ab eval "window.__fakeShell.translate.held = false; true" >/dev/null
expect "放开以后：评论都换成译文，引用的那条跟着翻，按钮变「全部显示原文」（防：翻好了不换；引用的还是外文）" \
  "$T.comments().every((id) => $T.state(id) === 'translated') && $T.text('k6') === '译文：Plain reply number 6' \
   && $S.\$('.detail-pane [data-post-id=k1] .td-quote-text')?.textContent === '译文：A quoted line' && $T.label() === '全部显示原文'"
check "第一条没跟着翻（防：「全部翻译」把原帖也翻了）" "$S.\$('.detail-pane .tweet-detail > .td-translate')?.dataset.translate === 'idle'"

ab eval "$T.all().click(); true" >/dev/null
expect "点「全部显示原文」：评论都换回原文，按钮变「全部显示译文」" \
  "$T.comments().every((id) => $T.state(id) === 'original') && $T.text('k6') === 'Plain reply number 6' && $T.label() === '全部显示译文'"
ab eval "$T.all().click(); true" >/dev/null
expect "再点「全部显示译文」：都回到中文" "$T.comments().every((id) => $T.state(id) === 'translated') && $T.label() === '全部显示原文'"

# 换一条从头来（12 条外文）：翻着时再点停下，在翻的两组照样回来、第三组不再要；再点只翻剩下的；没翻成停下、按钮变「重试全部翻译」
ab eval "const it = window.__fakeShell.items[1]; window.__fakeShell.setDetail(it.id, $T.conversation(it, true)); window.__fakeShell.translate.parts.length = 0;
  window.__fakeShell.translate.held = true; $S.rows()[1].click(); true" >/dev/null
expect "换一条：又是「全部翻译」（检查自己的准备）" "$T.label() === '全部翻译' && $T.state('k11') === 'idle'"
ab eval "$T.all().click(); true" >/dev/null
expect "点了以后先要两组、第三组等着（防：一下子全交出去，停不下来）" \
  "JSON.stringify($T.parts()) === JSON.stringify(['comments:a,k1,k2,k3,k4', 'comments:k5,k6,k7,k8,k9']) && $T.label() === '翻译中 0/12' &&
      $T.state('k10') === 'idle'"
ab eval "$T.all().click(); true" >/dev/null
expect "翻着时再点：停下，按钮回到「全部翻译」（防：停不下来）" "$T.label() === '全部翻译'"
ab eval "window.__fakeShell.translate.held = false; true" >/dev/null
expect "在翻的两组照样回来换成中文，第三组没再要、还是外文（防：停了还接着翻）" \
  "$T.comments().slice(0, 10).every((id) => $T.state(id) === 'translated') && $T.state('k10') === 'idle' && $T.state('k11') === 'idle' \
   && $T.parts().length === 2 && $T.label() === '全部翻译'"

ab eval "window.__fakeShell.translate.fail = '模型那边说：额度用完了'; $T.all().click(); true" >/dev/null
expect "再点只交剩下的两条；模型那边没成：提示条说原因，按钮变「重试全部翻译」（防：翻过的又交一遍；没成了还写「翻译中」）" \
  "$T.parts().at(-1) === 'comments:k10,k11' && $T.toasts().includes('翻译失败：模型那边说：额度用完了') && $T.label() === '重试全部翻译' && $T.state('k10') === 'idle'"
ab eval "window.__fakeShell.translate.fail = null; $T.all().click(); true" >/dev/null
expect "点「重试全部翻译」：剩下的翻好，按钮变「全部显示原文」" "$T.comments(true).every((id) => $T.state(id) === 'translated') && $T.label() === '全部显示原文'"
no_page_errors "全部翻译"
