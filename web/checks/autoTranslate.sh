# 网页检查：存进来的外文后台自己翻（browserCheck.sh 拼进来跑，待定第 274 张；用 browserCheck.sh 的 open_shell、$S，lib/settingsPage.zsh 的 open_settings_page、$T）。
# 1 详情：排着的正文下面写「等待翻译」和「立即翻译」；轮到它时正文、在翻的评论写「正在翻译」，评论区那颗按钮也是，点了不算；
#   没翻成写为什么、能重试；正文好了、评论没翻成的，原因在评论区那颗按钮上；长的原因放得下；
# 2 设置「AI 功能」：选了翻译的模型才有「保存后自动翻译」的开关和下面几行，以前存的先说几条、大概多少钱，点了才翻，能停、能重试。
# 假后台这两样在 fakeTranslate.ts 的 auto、fakeAutoTranslate.ts。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null

if section 1 详情; then
open_shell ""
ab eval "$(cat <<'JS'
window.__at = (() => {
  const S = window.__shell, F = window.__fakeShell, it = F.items[0];
  const foreign = (id, handle, text) => ({ id, url: `https://x.com/${handle}/status/${id}`, author_handle: handle, author_name: handle,
      text, published_at: it.published_at, media: [], quote: [], translatable: true });
  const put = () => F.setDetail(it.id, {
    id: it.id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/内容.md',
    root: foreign('r', it.author_handle, 'A paper lantern drifting over the harbour'), thread: [],
    comments: ['Who folded it', 'The wind did', 'Where does it land']
      .map((text, k) => ({ post: foreign('k' + k, 'user' + k, text), by_author: false, replies: [] })),
  });
  const auto = (state) => F.translate.auto(it.id, state);
  const line = () => S.$('.detail-pane .tweet-detail > .td-translate');
  const said = (sel) => line()?.querySelector(sel)?.textContent;
  const read = () => [line()?.dataset.translate, said('.td-translate-note'), said('button')].join('|');
  const of = (id) => S.$(`.detail-pane [data-post-id="${id}"] .td-translate`)?.dataset.translate ?? null;
  const all = () => S.$('.detail-pane .replies-translate');
  return { put, auto, line, read, of, all, open: () => S.rows()[0].click() };
})(); true
JS
)" >/dev/null
A=window.__at
ab eval "window.__fakeShell.ai.uses = { translate: 'm00000001' }; $A.put(); $A.auto({ phase: 'waiting' }); $A.open(); true" >/dev/null
expect "排着：正文下面写在等，想先看的能点（防：打开还是外文，不知道会不会自己翻）" "$A.read() === 'waiting|等待翻译|立即翻译' || $A.read()"
check "评论照旧各自能点，评论区那颗还是「全部翻译」" "$A.of('k0') === 'idle' && $A.all()?.textContent === '全部翻译'"

ab eval "$A.auto({ phase: 'running', translating: ['k0', 'k1'] }); true" >/dev/null
expect "轮到它了：正文、在翻的两条评论都写正在翻译，没轮到的那条不写" \
  "$A.read() === 'running||正在翻译' && $A.of('k0') === 'running' && $A.of('k1') === 'running' && $A.of('k2') === 'idle' || $A.read()"
ab eval "window.__asked = window.__fakeShell.translate.parts.length; $A.all().click(); true" >/dev/null
check "评论区那颗写「正在翻译」，点了不再叫一遍（防：后台翻着，又点一下，同几条花两份钱）" \
  "$A.all().dataset.translate === 'auto' && $A.all().textContent === '正在翻译' && window.__fakeShell.translate.parts.length === window.__asked"

why='余额不足，请到服务商的网站充值，或在设置的「AI 功能」中为翻译换一个模型'
ab eval "$A.auto({ phase: 'failed', problem: '$why' }); true" >/dev/null
expect "没翻成：写为什么，能重试（防：一直是外文，不知道出了什么事）" "$A.read() === 'failed|自动翻译失败：$why|重试翻译' || $A.read()"
check "原因长，按钮不被挤折行，也不超出这一栏" "(() => { const button = $A.line().querySelector('button').getBoundingClientRect(); \
  const row = $A.line().getBoundingClientRect(); \
  return button.height < 30 && button.right <= row.right + 0.5 || JSON.stringify([button.height, button.right, row.right]); })()"
ab eval "$A.line().querySelector('button').click(); true" >/dev/null
expect "点「重试翻译」：翻好换成中文，那句原因收起来" "$A.read() === 'translated||显示原文' || $A.read()"
ab eval "$A.auto({ phase: 'failed', problem: '余额不足' }); true" >/dev/null
expect "正文好了、评论没翻成：评论区那颗写「重试全部翻译」，悬停说为什么（防：正文是中文，看不出评论停住了）" \
  "$A.all()?.textContent === '重试全部翻译' && $A.all().dataset.tip === '自动翻译失败：余额不足' \
  && $A.read() === 'translated||显示原文' || $A.all()?.outerHTML"
no_page_errors "自动翻译：详情"
fi

if section 2 设置; then
open_settings_page
AT="window.__fakeShell.autoTranslate"
auto_row() { print -r -- "$T.row('$1')"; }
auto_label() { print -r -- "($(auto_row $1)?.querySelector('.set-label')?.textContent ?? '')"; }
auto_desc() { print -r -- "($(auto_row $1)?.querySelector('.set-desc')?.textContent ?? '')"; }
auto_posts="window.__fakeShell.sent.filter((one) => one.type === 'request' && one.method === 'POST' && one.path === '/v1/translating')"
auto_posts+=".map((one) => JSON.parse(one.body).action).join()"
ab eval "Object.assign($AT, { items: 57, prompts: 17, letters: 280000 })" >/dev/null
enter_settings 'AI 功能'
expect "选了翻译的模型：有「保存后自动翻译」，默认开着，写明要花钱" "$(auto_row 保存后自动翻译)?.querySelector('[role=switch]')?.getAttribute('aria-checked') === 'true' \
  && $(auto_desc 保存后自动翻译) === '外文内容自动译为中文，会产生接口费用'"
check "以前存的先说几条、多少字、大概多少钱，没点什么都没发（防：一升级就悄悄花掉一笔）" "$(auto_label 自动翻译-left) === '57 条收藏、17 条提示词尚未翻译' \
  && $(auto_desc 自动翻译-left) === '共 28 万个字母，接口费用约 2～28 元，视所选模型而定' && $auto_posts === ''"
ab eval "$pace.hold('autoTranslate'); $(auto_row 自动翻译-left).querySelector('button').click()" >/dev/null
expect "点「全部翻译」：写还剩几条，能停" "$(auto_label 自动翻译-now) === '正在翻译，还剩 74 条' && $(auto_row 自动翻译-now).querySelector('button')?.textContent === '停止' \
  && !$(auto_row 自动翻译-left)"
ab eval "$pace.step('autoTranslate')" >/dev/null
expect "翻着：数自己往下走" "$(auto_label 自动翻译-now) === '正在翻译，还剩 54 条' || $(auto_label 自动翻译-now)"
ab eval "$(auto_row 自动翻译-now).querySelector('button').click()" >/dev/null
expect "点「停止」：剩下的回到「尚未翻译」，想翻再点" "!$(auto_row 自动翻译-now) && !!$(auto_row 自动翻译-left)"
ab eval "$(auto_row 保存后自动翻译).querySelector('[role=switch]').click()" >/dev/null
expect "关掉开关：后台记下了（防：看着关了，新存的还在花钱）" "$auto_posts === 'fill,stop,off' && $AT.on === false \
  && $(auto_row 保存后自动翻译).querySelector('[role=switch]').getAttribute('aria-checked') === 'false' || $auto_posts"
to_tab 模型
ab eval "Object.assign($AT, { on: true, waiting: 12, filling: 0, failed: 0, stopped: '余额不足', \
  until: new Date(new Date().setHours(23, 20)).toISOString() })" >/dev/null
to_tab 'AI 功能'
expect "停住了：红字写原因、几点自己再试，也能马上重试（防：半天不动，不知道要做什么）" "$(auto_label 自动翻译-now) === '自动翻译已停止，还剩 12 条' \
  && $(auto_desc 自动翻译-now) === '余额不足（23:20 自动重试）' \
  && !!$(auto_row 自动翻译-now).querySelector('[data-tone=error]') && $(auto_row 自动翻译-now).querySelector('button').textContent === '重试'"
# 断开画出来了再连上：写在同一下里，页面偶尔把两下并成一下，没有重新去读选了哪个模型
ab eval "window.__fakeShell.ai.uses.translate = undefined; window.__fakeShell.setOnline(false)" >/dev/null
expect "（后台先断开）" "$(auto_row 保存后自动翻译).querySelector('[role=switch]').disabled"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "没选翻译的模型：这几行都不出（防：开着的开关其实什么都不做）" "!$(auto_row 保存后自动翻译) && !$(auto_row 自动翻译-now)"
no_page_errors "自动翻译：设置"
fi
