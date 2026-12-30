# 全链路检查的一段：存一条收藏，里面的提示词自己整理出来，在「提示词」那一页点一下就能复制（提示词第 05 张），能改名、移到废纸篓、撤销（第 06 张），能换图（第 13 张）。
# 跑检查.sh 拼进来跑（source），接在 AI模型 后面，用它留下的 $model_id（指着本机的假 AI 服务，怎么答在 假提示词模型.py）
# 和 ev、expect、save、pasteboard、$press、$type_into、$bundle_id、$media_port、$work、$library、$agent_port。
# 开着那一页 → 存一条只讲思路的、一条带图带提示词的，什么都不点 → 墙上来了一格，画着它的图 → 指着它、点露出来的名字，剪贴板里和原文一样
# → 右键改名、移到废纸篓 → 按两回 ⌘Z，一样一样撤回来 → 换成拼图里的一格，再撤回来 → 再存一条英文的，自己翻好，点开就是中文，复制的也是中文（第 08、19 张）。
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

# 它带的图是一张四格的拼图：换图那一步从里面挑一格
python3 - $work/图/lanterns.png <<'PY'
import struct, sys, zlib
gap, wide, high = 12, 288, 188
tints = [(190, 90, 60), (70, 140, 90), (60, 100, 180), (170, 140, 60)]
size = 3 * gap + 2 * wide, 3 * gap + 2 * high

def dot(x, y):
    (col, left), (row, top) = divmod(x - gap, wide + gap), divmod(y - gap, high + gap)
    if min(col, row) < 0 or max(col, row) > 1 or left >= wide or top >= high:
        return b"\xff\xff\xff"
    return bytes(tint + (left * 3 + top * 5) % 120 - 60 for tint in tints[row * 2 + col])

def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

rows = b"".join(b"\0" + b"".join(dot(x, y) for x in range(size[0])) for y in range(size[1]))
with open(sys.argv[1], "wb") as file:
    file.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", *size, 8, 2, 0, 0, 0))
               + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
PY
: >$work/AI.log
prompt_words="一盏纸灯笼挂在雨后的巷口，暖黄的光落在青石板上，水彩，柔和的边缘，画幅 3:2"
save 9701 e2e_tips "画灯笼的三个思路：先想光从哪来，再想地面湿不湿，最后才定画风"
save 9702 e2e_lantern "拿去就能用"$'\n'"提示词："$'\n'"$prompt_words"$'\n'"喜欢的话点个赞" "http://127.0.0.1:$media_port/lanterns.png"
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
# 剪贴板里就是 $1；$2 是这一步在看什么。先清空，点完再叫它
prompt_pasted() {
  local copied=""
  for _ in {1..30}; do
    copied=$(pasteboard "ObjC.unwrap(\$.NSPasteboard.pasteboardWithName('$bundle_id').stringForType(\$.NSPasteboardTypeString))")
    [[ -z $copied ]] || break
    nap 0.1
  done
  [[ $copied == "$1" ]] || { print -r -- "✗ $2，剪贴板里却是「$copied」"; return 1; }
  print -r -- "✓ $2"
}
prompt_pasted "$prompt_words" "点名字：剪贴板里就是那段提示词，一个字不差，前后的招呼没带上"
# 两条各判断一回，有提示词的那条整理一回
prompt_asked=$(grep -c fake-model $work/AI.log || true)
[[ $prompt_asked == 3 ]] || { print -r -- "✗ 一共该问三回，问了 $prompt_asked 回：$(cat $work/AI.log)"; exit 1; }
print -r -- "✓ 只讲思路的那条没拿去整理，有没有提示词和归类是同一回问的（防：每存一条都多花一份钱）"

# —— 改名、移到废纸篓、撤销：窗口里当场就变，资料库里那份 提示词.md 要跟着，文件夹还在原处
prompt_page=($library/提示词/*/提示词.md(N))
(( $#prompt_page == 1 )) || { print -r -- "✗ 资料库的「提示词」里该有一份 提示词.md：$(ls -R $library/提示词 2>&1)"; exit 1; }
prompt_items="[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')]"
# 墙上那一条叫什么：画面后面的名字要指着才画，照画面那颗按钮报的认
prompt_name="${prompt_cells}[0]?.querySelector('[data-face]')?.getAttribute('aria-label')"
prompt_binned="(document.querySelector('.sb [data-prompt-scope=trash] .nav-row-count')?.textContent ?? '')"
# 在墙上那一条点右键，挑「$1」
prompt_pick() {
  ev "(() => { const pic = ${prompt_cells}[0].querySelector('.prompt-pic'), r = pic.getBoundingClientRect(); \
pic.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 60, clientY: r.top + 60 })); return true; })()" >/dev/null
  expect "在它上面点右键：菜单里有「$1」" "$prompt_items.some((one) => one.textContent.startsWith('$1'))"
  ev "$prompt_items.find((one) => one.textContent.startsWith('$1')).click(); true" >/dev/null
}
# 等到 提示词.md 里的题目是「$1」；$2 是这一步防什么
prompt_filed() {
  for _ in {1..50}; do
    if grep -qxF "# $1" $prompt_page; then print -r -- "✓ 提示词.md 里的题目是「$1」（防：$2）"; return 0; fi
    nap 0.1
  done
  print -r -- "✗ 提示词.md 里的题目不是「$1」：$(head -12 $prompt_page 2>&1)"
  return 1
}
prompt_pick 重命名
expect "起名的小面板开着，原来的名字在框里" "document.querySelector('.name-panel input')?.value === '巷口的纸灯笼'"
ev "($type_into)('.name-panel input', '雨后巷口'); true" >/dev/null
ev "[...document.querySelectorAll('.name-panel button')].at(-1).click(); true" >/dev/null
expect "点「保存」：墙上换成新名字" "!document.querySelector('.name-panel') && $prompt_name === '展开「雨后巷口」' || $prompt_name"
prompt_filed 雨后巷口 "改名只改了窗口里的，或者文件夹跟着改了名，交给过 AI 的路径找不到了"
prompt_pick 移到废纸篓
expect "移到废纸篓：墙上没有了，侧栏废纸篓写着 1" "$prompt_cells.length === 0 && $prompt_binned === '1' || $prompt_binned"
# 墙上和侧栏当场就变，撤销要等后台答完才记上：提示条出来了才是记上了，机器慢时按早了等于没按
expect "说了一声「移到废纸篓」" "[...document.querySelectorAll('.toast-message')].some((one) => one.textContent === '已将「雨后巷口」移到废纸篓')"
ev "($press)('KeyZ', 'z'); true" >/dev/null
expect "按 ⌘Z：它回到墙上，还是新名字（防：撤销只在网页里变，后台还当它在废纸篓里）" "$prompt_name === '展开「雨后巷口」' && $prompt_binned === '' || JSON.stringify([$prompt_name, $prompt_binned])"
ev "($press)('KeyZ', 'z'); true" >/dev/null
expect "再按 ⌘Z：名字也回来了" "$prompt_name === '展开「巷口的纸灯笼」' || $prompt_name"
prompt_filed 巷口的纸灯笼 "撤回来了，文件里还是改过的名字"

# —— 换图：后台真的切开那张拼图，窗口里挑一格，墙上和资料库里都换成那一格的样子，再撤回来
prompt_drawn="${prompt_cells}[0]?.querySelector('.picture[data-on] > img:last-of-type')"
prompt_swaps="[...document.querySelectorAll('.swap-cell')]"
ev "window.__whole = $prompt_drawn.src; true" >/dev/null
prompt_pick 更换图片
expect "能换的都列出来，图也画得出来：拼图切开的四格、整张，现在用着的整张圈着（防：外框没放行这条路，或者图的地址窗口读不了）" \
  "$prompt_swaps.length === 5 && $prompt_swaps.every((one) => one.querySelector('img')?.naturalWidth > 0) \
    && ${prompt_swaps}[4].getAttribute('aria-pressed') === 'true' || document.querySelector('.swap-panel')?.innerText + $prompt_swaps.length"
ev "${prompt_swaps}[1].click(); true" >/dev/null
expect "点第二格：小面板收了，墙上只画那一格（防：后台说换好了，墙上还是整张拼图）" "(() => { const img = $prompt_drawn; \
return !document.querySelector('.swap-panel') && img?.src !== window.__whole && img.complete && img.naturalWidth > 200 && img.naturalWidth < 300 \
|| JSON.stringify([img?.src, img?.naturalWidth]); })()"
ev "($press)('KeyZ', 'z'); true" >/dev/null
expect "按 ⌘Z：又是整张（防：撤回去了，那张图的文件已经删掉，墙上是空的）" "(() => { const img = $prompt_drawn; \
return img?.complete && img.naturalWidth > 500 || JSON.stringify([img?.src, img?.naturalWidth]); })()"

# —— 外文的看中文：真的去问、真的存下，窗口里换过去，复制的就是看着的那份
prompt_model translate "\"$model_id\""
prompt_english="A paper lantern above a wet alley, warm light on the stones, watercolor, soft edges"
prompt_face() { ev "[...document.querySelectorAll('.prompt-swap [role=radio]')].find((one) => one.textContent === '$1').click(); true" >/dev/null; }
prompt_reads="(document.querySelector('.prompt-turn') ? '还在换' : document.querySelector('.prompt-unfold .prompt-text')?.textContent)"
save 9703 e2e_english "Here is the one I use"$'\n'"提示词："$'\n'"$prompt_english"
expect "英文写的也自己来到墙上" "$prompt_cells.length === 2 || document.querySelector('.prompts-page')?.innerText"
ev "${prompt_cells}[0].querySelector('[data-face]').click(); true" >/dev/null
expect "点开：什么都没点，已经是中文，能换着看（防：存进来的外文还要自己点一下才翻；后台翻好了，窗口里还是英文）" \
  "$prompt_reads === '译文：$prompt_english' && !!document.querySelector('.prompt-swap') || $prompt_reads"
: >$work/AI.log
pasteboard "\$.NSPasteboard.pasteboardWithName('$bundle_id').clearContents" >/dev/null
ev "document.querySelector('.prompt-unfold .prompt-copy').click(); true" >/dev/null
prompt_pasted "译文：$prompt_english" "复制的是看着的中文"
prompt_face 原文
expect "换回原文" "$prompt_reads === '$prompt_english' || $prompt_reads"
prompt_face 中文
expect "再看中文：直接有" "$prompt_reads === '译文：$prompt_english' || $prompt_reads"
prompt_asked=$(grep -c fake-model $work/AI.log || true)
[[ $prompt_asked == 0 ]] || { print -r -- "✗ 翻好以后不该再问，又问了 $prompt_asked 回：$(cat $work/AI.log)"; exit 1; }
print -r -- "✓ 来回换着看，没再问过模型（防：看一眼花一份钱）"
grep -qF "译文：$prompt_english" $library/提示词/*/提示词.md || { print -r -- "✗ 译文没写进 提示词.md：$(cat $library/提示词/*/提示词.md)"; exit 1; }
print -r -- "✓ 译文也写进了资料库的 提示词.md"

prompt_model promptGather null
prompt_model quickDecide null
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X：列表还是那些推文" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('.prompt-pane')"
