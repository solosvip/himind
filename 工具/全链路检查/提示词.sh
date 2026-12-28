# 全链路检查的一段：存一条收藏，里面的提示词自己整理出来，在「提示词」那一页点一下就能复制（提示词第 05 张）。跑检查.sh 拼进来跑（source），
# 接在 AI模型 后面，用它留下的 $model_id（指着本机的假 AI 服务，怎么答在 假提示词模型.py）和 ev、expect、save、pasteboard、$bundle_id、$media_port、$work、$agent_port。
# 开着那一页 → 存一条只讲思路的、一条带图带提示词的，什么都不点 → 墙上来了一格，画着它的图 → 指着它、点露出来的名字，剪贴板里和原文一样。
# 做完两样模型都撤掉，后面几段存东西不再问。每个 ✓ 后面写着它防什么问题。

# 给哪样功能选哪个模型（写 null 是不用了）
prompt_model() {
  local code
  code=$(curl -s -o $work/选提示词模型.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' \
    --data "{\"feature\": \"$1\", \"model\": $2}" "http://127.0.0.1:$agent_port/v1/ai/uses")
  [[ $code == 200 ]] || { print -r -- "✗ 给「$1」选模型没选上（$code）：$(cat $work/选提示词模型.txt)"; return 1; }
}
prompt_model promptGather "\"$model_id\""
ev "document.querySelector('.sb-nav [data-prompts]').click(); true" >/dev/null
expect "「提示词」那一页还空着，写着没给「自动归类」选模型、新存的不会自己认（防：一直等它自己来）" \
  "!!document.querySelector('.prompt-blank') && document.querySelector('.prompt-notice')?.textContent.includes('不会自动识别') \
    || document.querySelector('.prompts-page')?.innerText"
prompt_model quickDecide "\"$model_id\""
expect "选好了：那一行自己没了（防：外框不说一声，开着的这一页还写着没选）" "!document.querySelector('.prompt-notice')"

: >$work/AI.log
prompt_words="一盏纸灯笼挂在雨后的巷口，暖黄的光落在青石板上，水彩，柔和的边缘，画幅 3:2"
save 9701 e2e_tips "画灯笼的三个思路：先想光从哪来，再想地面湿不湿，最后才定画风"
save 9702 e2e_lantern "拿去就能用"$'\n'"提示词："$'\n'"$prompt_words"$'\n'"喜欢的话点个赞" "http://127.0.0.1:$media_port/photo.jpg"
prompt_cells="[...document.querySelectorAll('.prompt-wall [data-cell^=p]')]"
expect "存进来，什么都没点：它自己来到墙上，画着另存的那张图（防：要去收藏里一条条点；认出来了，图却没有）" "(() => { \
const img = ${prompt_cells}[0]?.querySelector('img'); return $prompt_cells.length === 1 && !!img && img.complete && img.naturalWidth > 0 \
&& img.src.startsWith('himind://files/prompt/') || document.querySelector('.prompts-page')?.innerText; })()"
# 名字平时藏在画面后面：和人用的时候一样，先指着，露出来了再点
expect "指着那张图：露出它的名字" "(() => { const pic = ${prompt_cells}[0].querySelector('.prompt-pic'); \
pic.dispatchEvent(new PointerEvent('pointermove', { bubbles: true })); \
return pic.dataset.up === 'name' && pic.querySelector('.prompt-foot b').textContent === '巷口的纸灯笼' || pic.innerText; })()"
pasteboard "\$.NSPasteboard.pasteboardWithName('$bundle_id').clearContents" >/dev/null
ev "${prompt_cells}[0].querySelector('.prompt-back').click(); true" >/dev/null
prompt_copied=""
for _ in {1..30}; do
  prompt_copied=$(pasteboard "ObjC.unwrap(\$.NSPasteboard.pasteboardWithName('$bundle_id').stringForType(\$.NSPasteboardTypeString))")
  [[ -z $prompt_copied ]] || break
  nap 0.1
done
[[ $prompt_copied == "$prompt_words" ]] || { print -r -- "✗ 剪贴板里和原文不一样：「$prompt_copied」"; exit 1; }
print -r -- "✓ 点名字：剪贴板里就是那段提示词，一个字不差，前后的招呼没带上"
# 两条各判断一回，有提示词的那条整理一回
prompt_asked=$(grep -c fake-model $work/AI.log || true)
[[ $prompt_asked == 3 ]] || { print -r -- "✗ 一共该问三回，问了 $prompt_asked 回：$(cat $work/AI.log)"; exit 1; }
print -r -- "✓ 只讲思路的那条没拿去整理，有没有提示词和归类是同一回问的（防：每存一条都多花一份钱）"

prompt_model promptGather null
prompt_model quickDecide null
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X：列表还是那些推文" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('.prompt-pane')"
