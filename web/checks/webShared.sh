# 网页检查：普通网页的翻译和原版里丢了的图（网页这条线第 06 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 翻译：外文网页的「正文」开头下面出「翻译」（原版里不出），点了标题和正文换成中文、能切回原文，列表那一行换成译文，没选模型去设置。
# 原版丢图：只在备份里的那张在原版里占好位置、盖上「从备份恢复」；网页比详情宽、整个缩小着时位置照缩小的算。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__ws = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const [first, second] = F.items.filter((one) => one.source === 'web' && !one.trashed);
  const detail = (it) => ({
    id: it.id, source: it.source, url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/网页/内容.md', thread: [], comments: [],
    root: { id: 'k' + it.id, url: it.url, author_handle: it.author_handle, author_name: it.author_name, text: '', published_at: it.published_at,
      media: [], quote: [],
      translatable: true, article: { title: 'A made-up post', cover: null, blocks: [
        { kind: 'markdown', text: 'Small tools are **fine** for notes.' }, { kind: 'markdown', text: '### Why it matters' }] } },
  });
  const body = () => S.$('.detail-pane .detail-body:not(.detail-ghost)');
  const line = () => body()?.querySelector('.web-detail > .td-translate') ?? null;
  const state = () => line()?.dataset.translate ?? null;
  const button = () => line()?.querySelector('button');
  const title = () => body()?.querySelector('.web-detail h1')?.textContent ?? null;
  const words = () => body()?.querySelector('.web-detail .md-body')?.textContent ?? '';
  const row = (id) => S.$(`.list-pane [data-row=article][data-item-id="${id}"]`);
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((t) => t.textContent);
  const frame = () => body()?.querySelector('.web-original iframe');
  const doc = () => frame()?.contentDocument;
  const ready = () => !!body()?.querySelector('.web-original[data-shown]') && doc()?.readyState === 'complete';
  const cover = () => body()?.querySelector('.original-lost-image') ?? null;
  // 盖的那一块和框里那张图现在在窗口里的位置差多少（框缩小着时照缩小的算）
  const apart = () => {
    const c = cover().getBoundingClientRect(), f = frame().getBoundingClientRect(), i = doc().getElementById('gone').getBoundingClientRect();
    const k = f.width / frame().clientWidth;
    const off = [c.left - f.left - i.left * k, c.top - f.top - i.top * k, c.width - i.width * k, c.height - i.height * k];
    return { off: off.map((n) => Math.round(n * 10) / 10), k };
  };
  return { first, second, detail, body, line, state, button, title, words, row, toasts, frame, doc, ready, cover, apart };
})();
JS
)" >/dev/null
W=window.__ws
ab eval "$S.\$('.sb-nav [data-source=\"web\"]').click()" >/dev/null
# 原型里的网页没存原版，点开就是「正文」
ab eval "window.__fakeShell.setDetail($W.first.id, $W.detail($W.first)); $W.row($W.first.id).click()" >/dev/null
expect "外文网页的「正文」开头下面是「翻译」（防：网页没有这一行）" "$W.state() === 'idle' && $W.button().textContent === '翻译' || JSON.stringify([$W.state(), !!$W.body()])"
check "「翻译」紧跟在开头下面、正文上面（防：放到正文最后，长文要滚到底才看得到）" \
  "$W.line().previousElementSibling?.classList.contains('rd-title') && $W.line().nextElementSibling?.matches('.web-note, .md-body')"
check "「翻译」离大标题 12、离正文第一段 20（防：贴着正文第一段，像那一段的小标题）" \
  "(() => { const gap = (a, b) => Math.round(b.getBoundingClientRect().top - a.getBoundingClientRect().bottom); const line = $W.line();
    const got = [gap(line.previousElementSibling, line), gap(line, line.nextElementSibling)];
    return got[0] === 12 && got[1] === 20 || JSON.stringify(got); })()"
ab eval "$W.original = $W.words(); $W.name = $W.title(); $W.button().click()" >/dev/null
expect "点了：标题和正文换成中文，标「译」、能「显示原文」" \
  "$W.title() === '译文：A made-up post' && $W.words().includes('译文：Small tools') && $W.state() === 'translated' && $W.button().textContent === '显示原文' \
  || JSON.stringify([$W.title(), $W.state(), $W.words().slice(0, 40)])"
expect "列表那一行换成译文标题" "$W.row($W.first.id).querySelector('.item-row-lead')?.textContent === '译文：A made-up post'"
ab eval "$W.button().click()" >/dev/null
expect "点「显示原文」：标题和正文回到原来的" \
  "$W.title() === $W.name && $W.words() === $W.original && $W.button().textContent === '显示译文' \
  || JSON.stringify([$W.name, $W.title(), $W.button()?.textContent, $W.original?.slice(0, 60), $W.words().slice(0, 60)])"
ab eval "window.__fakeShell.ai.uses = {}; window.__fakeShell.setDetail($W.second.id, $W.detail($W.second)); $W.row($W.second.id).click()" >/dev/null
expect "换一篇：是「翻译」（防：上一篇的状态带过来）" "$W.state() === 'idle'"
ab eval "$W.button().click()" >/dev/null
expect "没选翻译模型：提示条说清，带「打开设置」" \
  "$W.toasts().some((t) => t.includes('翻译模型')) && $S.\$\$('.toast:not([data-leaving]) button').some((b) => b.textContent === '打开设置')"

# —— 原版里丢了的图
ab eval "(() => { const F = window.__fakeShell, one = $W.first; const was = F.articles.get(one.id); F.articles.set(one.id, { ...was, original: true }); \
  F.detailBackup(one.id, { images: [], pages: ['aaaaaaaaaaaaaaaa.png'] }); $W.row(one.id).click(); })()" >/dev/null
expect "这一篇改成存下了原版：先看原版，没有「翻译」（用户定的只在「正文」里）" "$W.ready() && !$W.line()"
ab eval "(() => { const img = $W.doc().createElement('img'); img.id = 'gone'; img.src = '原版/aaaaaaaaaaaaaaaa.png'; \
  $W.doc().querySelector('main').append(img); })()" >/dev/null
expect "只在备份里、没说自己多大的那张：占一块位置，盖着「从备份恢复」（防：原版里丢的图什么都不显示）" \
  "!!$W.cover()?.querySelector('button') && $W.cover().textContent.includes('从备份恢复') && $W.cover().getBoundingClientRect().height >= 88"
expect "盖得正对着那张图，框缩小着时照缩小的算（防：盖到别处去）" \
  "(() => { const a = $W.apart(); return a.k < 0.99 && a.off.every((n) => Math.abs(n) <= 1) || JSON.stringify(a); })()"
no_page_errors "网页的翻译和丢图"
