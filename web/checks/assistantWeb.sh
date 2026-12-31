# 网页检查：助手上网查到的、写出来的稿子（助手第 15 张；browserCheck.sh 拼进来跑，自己开页，用 open_shell 和 $S）。
# 答话里指着网上的一页，点了在浏览器里打开，窗口不动；长的答话下面能复制（1）；报告的来源里多「网页」一组（2）；设置里关得掉（3）。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
W=window.__aw
open_web() {
  open_shell "${1-}"
  ab eval "$(<$here/assistantWebHelpers.js); $W.F.ai.uses.assistant = 'm00000002'" >/dev/null
}

if section 1 网上查到的、写的稿子; then
open_web
ab eval "window.__at = $S.title(); $pace.hold('assistant'); $W.say('上网查一下纸船能漂多久')" >/dev/null
expect "（说出去了）" "$W.F.assistant.talk.length === 1"
ab eval "$pace.step('assistant')" >/dev/null
expect "正在搜什么写得出（防：上网那几秒里，看不出它在往外发什么）" "$W.shown().includes('正在上网搜索「上网查一下纸船能漂多久') || $W.shown()"
ab eval "$pace.release('assistant')" >/dev/null
expect "答完：网上的两页列在下面，写着题目和哪个网站（防：看不出哪句是网上的、哪句是自己收藏的）" \
  "$W.open() && !$W.busy() && $W.told() === '纸船下水试验记录｜paperboat.example,哪种纸泡了水不散｜zhi.example' || $W.told()"
ab eval "$W.refs()[0].click()" >/dev/null
expect "点一页：在浏览器里打开那个网址，窗口还停在原来那页（防：窗口自己跳走）" \
  "$W.opened() === 'https://paperboat.example/water?id=1' && $S.title() === window.__at || $W.opened()"
ab eval "$W.cites()[1].click()" >/dev/null
expect "点话里的小数字也一样" "$W.opened() === 'https://zhi.example/a' && !$W.refs().some((one) => one.hasAttribute('aria-current')) || $W.opened()"
check "复制的图标和上面的字左边对齐" "Math.abs($W.copyLeft()) <= 2 || String($W.copyLeft())"
ab eval "$S.holdToasts(); $W.say('写一段纸船下水的稿子')" >/dev/null
expect "（稿子写好了）" "$W.count() === 2 && !$W.busy() && !!$W.copy()"
ab eval "$W.copy().click()" >/dev/null
expect "复制出来的是能直接用的稿子：分段分点照旧，不带井号、星号（防：贴到别处还要自己删记号）" \
  "$W.isDraft() && $S.\$('.toast')?.textContent.includes('已复制') || JSON.stringify($S.sentLast('copy'))"
ab eval "$W.say('随便说说')" >/dev/null
expect "一句话的答话下面不放复制（防：每句下面都多一行）" "$W.count() === 3 && !$W.busy() && !$W.copy() || $W.last()?.textContent"
no_page_errors "助手上网查：聊天"
fi

if section 2 报告里的网页; then
open_web "?sources=all&projects=12&prompts=12&films=6"
ab eval "$W.cite(); $S.\$('.sb-nav [data-assistant]').click()" >/dev/null
expect "（到助手那一页）" "$S.title() === '写过的报告' && $W.reports().length > 0 && !$S.animating() || $S.title()"
ab eval "$W.reports()[0].click()" >/dev/null
expect "来源里网页单独一组，写着是哪个网站（防：网上来的混在收藏里）" \
  "$W.heads().at(-1) === '网页' && $W.source() === '纸船下水试验记录｜paperboat.example' || JSON.stringify([$W.heads(), $W.source()])"
check "题目下面写有几条来自网页（防：用了网页，还写着没有上网）" "$S.\$('.rp-meta').textContent.endsWith('用了 10 条 · 其中 1 条来自网页') || $S.\$('.rp-meta').textContent"
ab eval "$W.beside().at(-1).click()" >/dev/null
expect "点它在浏览器里打开，右边那一列不动" "$W.opened() === 'https://paperboat.example/water?id=1' && $W.beside().length > 1 || $W.opened()"
no_page_errors "助手上网查：报告"
fi

if section 3 设置里关得掉; then
open_settings_page
ab eval "window.__fakeShell.ai.uses.assistant = 'm00000002'" >/dev/null
enter_settings 'AI 功能'
line="$T.row('上网查找')"
expect "助手选了模型，下面多一行开关，默认开着，写明搜索词会发给谁（防：不知道什么会离开这台 Mac）" \
  "$line?.querySelector('[role=switch]').getAttribute('aria-checked') === 'true'
    && $line.querySelector('.set-desc').textContent.includes('搜索词会发送给 DuckDuckGo 或 360 搜索')"
ab eval "$line.querySelector('[role=switch]').click()" >/dev/null
expect "关掉：后台只记下这一个，那一行写关了以后怎么答" "window.__fakeShell.settings.automatic.web === false
  && window.__fakeShell.settings.automatic.check === true && $line.querySelector('.set-desc').textContent.startsWith('已关闭')"
no_page_errors "助手上网查：设置"
fi
