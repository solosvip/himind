# 全链路检查的一段（第 23 张工单）：存一条英文的，到列表里打开它点「翻译」，后台用分给外文翻译的那个模型（本机的假 AI 服务）翻成中文；
# 内容.md 末尾多了「译文」一节，列表那一行换成译文。最后删掉那个模型，钥匙串里它的密钥也没了。
# 跑检查.sh 拼进来跑（source），接在 AI模型.sh 后面（设置开着、加好了一个模型），用它留下的 $model_id 和 跑检查.sh 的 open_ai、$ai_group、save、ev、expect、$work、$library。
TWEET_LANG=en save 9007 e2e_english "Translate me in the real window"
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "点「返回」离开设置" "!!document.querySelector('.sb [data-scope=\"\"]')"
ev "document.querySelector('.sb [data-scope=\"\"]').click(); true" >/dev/null
expect "回到全部推文：英文的那条在最上面" "($author)(${rows}[0]) === '@e2e_english'"
ev "${rows}[0].click(); true" >/dev/null
expect "打开它：正文下面一行「翻译」" "document.querySelector('.tweet-detail > .td-translate button')?.textContent === '翻译'"
: >$work/AI.log
ev "document.querySelector('.tweet-detail > .td-translate button').click(); true" >/dev/null
expect "点「翻译」：后台问了分给外文翻译的模型，正文换成中文、标「译」（防：外框不转这条路、后台没去问模型）" \
  "document.querySelector('.tweet-detail-text')?.textContent === '译文：Translate me in the real window'
    && !!document.querySelector('.tweet-detail > .td-translate .tw-translated')"
grep -qF '"authorization": "Bearer sk-e2e-good"' $work/AI.log || { print -r -- "✗ 翻译时后台没带上钥匙串里的密钥去问：$(cat $work/AI.log)"; exit 1; }
print -r -- "✓ 翻译时后台从钥匙串拿出密钥，去问分给外文翻译的那个模型"
english=$(grep -rlF --include=内容.md 'Translate me in the real window' $library | head -1)
if [[ -n $english ]] && grep -qF '## 译文' $english && grep -qF '译文：Translate me in the real window' $english; then
  print -r -- "✓ 内容.md 末尾多了「译文」一节（防：译文只在窗口里，AI 读 内容.md 读不到）"
else
  print -r -- "✗ 内容.md 里没有译文：${english:-找不到那一条的 内容.md}"; exit 1
fi
expect "列表那一行换成译文（「译」字标记只在详情里，界面整理第 02 张）" "${rows}[0].querySelector('.item-row-lead')?.textContent === '译文：Translate me in the real window'"
open_ai
ev "document.querySelector('$ai_group [data-model] [aria-label^=管理]').click(); true" >/dev/null
expect "点「管理」：菜单里有删除" "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].some((one) => one.textContent.includes('删除'))"
ev "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].find((one) => one.textContent.includes('删除')).click(); true" >/dev/null
expect "点删除：先问一句" "!!document.querySelector('.confirm .confirm-actions')"
ev "document.querySelector('.confirm [data-answer=yes]').click(); true" >/dev/null
# 翻译那一行怎么说看这台 Mac 上有没有能用的本机 AI 工具（检查版也会去找）：有是「未选择模型」，没有是「还没有可用的模型」
expect "确认删除：这一行没了" "document.querySelectorAll('$ai_group [data-model]').length === 0"
ev "document.querySelector('.sb [data-tab=\"AI 功能\"]').click(); true" >/dev/null
expect "「AI 功能」里翻译那一行写着没有模型可用" "/^(未选择模型|还没有可用的模型)/.test(document.querySelector('.settings [data-row=翻译] .set-desc')?.textContent ?? '')"
for _ in {1..30}; do security find-generic-password -s $keys_service -a $model_id >/dev/null 2>&1 || break; sleep 0.1; done
security find-generic-password -s $keys_service -a $model_id >/dev/null 2>&1 && { print -r -- "✗ 删了模型，钥匙串里它的密钥还在"; exit 1; }
print -r -- "✓ 删了模型，钥匙串里它的密钥一起删了（防：钥匙串里越攒越多用不上的密钥）"
