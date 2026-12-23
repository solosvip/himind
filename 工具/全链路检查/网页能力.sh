# 全链路检查的一段：普通网页也有别的来源的那几样（网页这条线第 06 张）。跑检查.sh 拼进来跑（source），接在 公众号恢复.sh 后面：
# 备份盘加好了、设置开在「备份」、本机的假 AI 服务还开着，用它的 ev、check、expect、backup_now、save 那一套。
# 真窗口、真后台、真 restic 走一遍：原版里丢了的图能「从备份恢复」；外文网页在「正文」里点「翻译」；列表右键、详情「更多」、⌘K、快捷键
# 对网页一样能用；设置「下载媒体」里有「网页」一行。每个 ✓ 后面写着它防什么问题；几处拍一张真窗口的照，留给人看。
cap_url="https://blog.example.com/e2e/english"
cap_saved=$(python3 - "$cap_url" <<'PY' \
  | curl -s -o $work/存-网页能力.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data-binary @- "http://127.0.0.1:$agent_port/v1/collect"
import json, sys
url = sys.argv[1]
content = ('<div xmlns="http://www.w3.org/1999/xhtml"><p>Small tools are fine for notes.</p>'
           '<h2>Why it matters</h2><p>Write less, read more.</p></div>')
raw = {"url": url, "title": "A made-up post about small tools", "site": "Made-up Blog", "author": "Sam", "description": "Why short notes work",
       "content": content, "recognized": True}
print(json.dumps({"version": 2, "source": "web", "action": "save", "page_url": url,
                  "root": {"kind": "article", "id": "blog.example.com/e2e/english", "url": url},
                  "raw": raw, "captured_at": "2026-12-08T01:00:00Z"}, ensure_ascii=False))
PY
)
[[ $cap_saved == 200 ]] || { print -r -- "✗ 存英文网页没存上（$cap_saved）：$(cat $work/存-网页能力.txt)"; exit 1; }
cap_id=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["item_id"])' $work/存-网页能力.txt)
# 原版：一张没写自己多大的图（网页里很常见），丢了也要有地方放「从备份恢复」
cap_pack=$(python3 - "$cap_url" $work/图/photo.jpg <<'PY' \
  | curl -s -o $work/存-网页能力原版.txt -w '%{http_code}' -X POST -H 'Origin: chrome-extension://himind-check' \
    -H 'Content-Type: application/octet-stream' --data-binary @- "http://127.0.0.1:$agent_port/v1/page?item=$cap_id&width=1440&height=900"
import base64, sys
url, picture = sys.argv[1], open(sys.argv[2], "rb").read()
line = "----MultipartBoundary--himindE2E--x----"
page = ('<!DOCTYPE html><html><head><meta charset="utf-8"><link rel="stylesheet" href="cid:css-1@mhtml.blink"></head><body>'
        '<p>Small tools are fine for notes.</p><img src="https://img.example.com/lost.jpg"><p>Write less, read more.</p></body></html>')
parts = [("text/html", "<frame-1@mhtml.blink>", url, page.encode()),
         ("text/css", "<css-1@mhtml.blink>", "",
          b"body { margin: 0 auto; max-width: 640px; padding: 24px; font: 17px/1.7 -apple-system } img { display: block; max-width: 100% }"),
         ("image/jpeg", None, "https://img.example.com/lost.jpg", picture)]
out = [f"From: <Saved by Blink>\r\nSnapshot-Content-Location: {url}\r\nMIME-Version: 1.0\r\n"
       f'Content-Type: multipart/related;\r\n\ttype="text/html";\r\n\tboundary="{line}"\r\n\r\n']
for kind, ident, place, data in parts:
    out.append(f"\r\n--{line}\r\nContent-Type: {kind}\r\n" + (f"Content-ID: {ident}\r\n" if ident else "")
               + "Content-Transfer-Encoding: base64\r\n" + (f"Content-Location: {place}\r\n" if place else "") + "\r\n" + base64.encodebytes(data).decode())
sys.stdout.write("".join(out) + f"\r\n--{line}--\r\n")
PY
)
[[ $cap_pack == 200 ]] || { print -r -- "✗ 交原版没收下（$cap_pack）：$(cat $work/存-网页能力原版.txt)"; exit 1; }
cap_folder=$library/$(sqlite3 "file:$library/数据库/核心库.sqlite?mode=ro" "select folder from items where id = $cap_id")
cap_pictures=( $cap_folder/原版/*.jpg(N) )
(( ${#cap_pictures} == 1 )) || { print -r -- "✗ 原版里那张图没存进 原版/：$(ls $cap_folder $cap_folder/原版 2>&1)"; exit 1; }
cap_picture=${cap_pictures[1]}
cp $cap_picture $work/网页找回前

# 拍一张真窗口的照（这台机器不让截窗口就跳过，不算没过）
cap_shot() {
  local id
  id=$(swift $here/窗口编号.swift $shell_pid 2>/dev/null || true)
  sleep 0.6  # 等出场动画走完
  [[ -n $id ]] && screencapture -x -o -l $id $shots/网页-$1.png 2>/dev/null && print -r -- "· 拍照：$shots/网页-$1.png" || print -r -- "· 网页-$1 没拍成照，跳过"
}

backup_now "存了带原版的网页再备份一回"
rm $cap_picture
backup_now "原版里那张没了再备份一回"
cap_missing="select count(*) from backup_differences where kind = 'missing' and folder = (select folder from items where id = $cap_id)"
for _ in {1..100}; do (( $(sqlite3 "file:$library/数据库/核心库.sqlite?mode=ro" $cap_missing) > 0 )) && break; sleep 0.1; done
(( $(sqlite3 "file:$library/数据库/核心库.sqlite?mode=ro" $cap_missing) > 0 )) \
  || { print -r -- "✗ 原版里那张没了，备份完后台没比出来只剩备份里有"; exit 1; }
print -r -- "✓ 原版里的图在本机丢了，备份比得出来（防：原版/ 里的文件不在比对范围里，丢了没人知道）"

ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "回到列表" "!!document.querySelector('.sb-nav [data-source=web]')"
ev "document.querySelector('.sb-nav [data-source=web]').click(); true" >/dev/null
cap_row="document.querySelector('[data-row=article][data-item-id=\"$cap_id\"]')"
expect "点「网页」：新存的这篇在列表里" "!!$cap_row"
ev "$cap_row.click(); true" >/dev/null
cap_body="document.querySelector('.detail-pane .detail-body:not(.detail-ghost)')"
cap_frame="$cap_body?.querySelector('.web-original iframe')"
cap_tile="$cap_body?.querySelector('.original-lost-image')"
expect "打开它：原版里那张打不开的地方盖上「本机文件已丢失」和「从备份恢复」（防：真窗口里框说的位置收不到，原版里空一块什么都没有）" \
  "$cap_tile?.querySelector('.picture-lost [role=img]')?.textContent === '本机文件已丢失'
    && $cap_tile?.querySelector('.picture-lost button')?.textContent.trim() === '从备份恢复'"
cap_shot 原版丢图
ev "$cap_tile.querySelector('.picture-lost button').click(); true" >/dev/null
for _ in {1..300}; do [[ -e $cap_picture ]] && break; sleep 0.1; done
cmp -s $cap_picture $work/网页找回前 || { print -r -- "✗ 点了「从备份恢复」，原版里那张没回来，或者和丢之前的不一样：$(ls -l $cap_picture 2>&1)"; exit 1; }
print -r -- "✓ 点了「从备份恢复」：后台从备份盘取回原版里这张，和丢之前一个字节不差（防：只改了界面、后台没去取）"
expect "框里那张重新载入了，替换图撤掉" "!$cap_tile"
cap_shot 原版恢复后

# —— 翻译：设置里那一套前面查过了，这里经本地接口分一个本机的假模型给外文翻译
cap_model=$(curl -s -X POST -H 'Content-Type: application/json' \
  --data "{\"name\": \"e2e-web\", \"url\": \"http://127.0.0.1:$ai_port/v1\", \"model\": \"fake-model\", \"key\": \"sk-e2e-good\"}" \
  "http://127.0.0.1:$agent_port/v1/ai/models" | python3 -c 'import json, sys; print(json.load(sys.stdin)["models"][-1]["id"])')
# 接口只管添加；界面上加完还要指给外文翻译，这里照做一步
curl -s -o /dev/null -X POST -H 'Content-Type: application/json' --data "{\"feature\": \"translate\", \"model\": \"$cap_model\", \"agree\": false}" \
  "http://127.0.0.1:$agent_port/v1/ai/uses"
cap_pick="(name) => [...document.querySelectorAll('.detail-pane .tb .segmented [role=radio]')].find((one) => one.textContent === name)"
ev "($cap_pick)('正文').click(); true" >/dev/null
cap_line="$cap_body?.querySelector('.web-detail > .td-translate')"
expect "切到「正文」：大标题下面一行「翻译」（防：网页没有这一行）" "$cap_line?.querySelector('button')?.textContent === '翻译'"
cap_shot 翻译前
ev "$cap_line.querySelector('button').click(); true" >/dev/null
expect "点「翻译」：标题和正文换成中文、标「译」（防：外框不转、后台说「暂不支持」、长文等不到回话）" \
  "$cap_body?.querySelector('.web-detail h1')?.textContent === '译文：A made-up post about small tools'
    && $cap_body?.querySelector('.web-detail .md-body')?.textContent.includes('译文：Write less, read more.')
    && !!$cap_line?.querySelector('.tw-translated')"
check "翻过以后小标题还是小标题（防：标题的 # 跟着进了译文、当字露出来）" \
  "[...$cap_body.querySelectorAll('.web-detail .md-body :is(h2, h3, h4)')].some((h) => h.textContent === '译文：Why it matters')"
check "「翻译」那一行离大标题 12、离正文第一段 20（防：真窗口里贴着第一段）" \
  "(() => { const line = $cap_line, gap = (a, b) => Math.round(b.getBoundingClientRect().top - a.getBoundingClientRect().bottom);
    const got = [gap(line.previousElementSibling, line), gap(line, line.nextElementSibling)];
    return got[0] === 12 && got[1] === 20 || JSON.stringify(got); })()"
expect "列表那一行换成译文标题" "$cap_row?.querySelector('.item-row-lead')?.textContent === '译文：A made-up post about small tools'"
grep -qF '## 译文' $cap_folder/内容.md && grep -qF '译文：Write less, read more.' $cap_folder/内容.md \
  || { print -r -- "✗ 内容.md 里没有译文：$(tail -8 $cap_folder/内容.md)"; exit 1; }
print -r -- "✓ 内容.md 末尾多了「译文」一节"
cap_shot 翻译后
curl -s -o /dev/null -X POST -H 'Content-Type: application/json' --data "{\"id\": \"$cap_model\"}" "http://127.0.0.1:$agent_port/v1/ai/models/delete"

# —— 菜单、⌘K、快捷键
cap_items="[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].map((one) => one.textContent).join('｜')"
# 菜单只听 document 上的按键，发在焦点上（照人按的那样冒上去）
cap_escape="(document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown',
  { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true })); true"
ev "(() => { const r = $cap_row.getBoundingClientRect(); $cap_row.dispatchEvent(new MouseEvent('contextmenu',
  { bubbles: true, cancelable: true, clientX: r.left + 60, clientY: r.top + 30 })); return true; })()" >/dev/null
expect "列表里右键这一篇：打开原文、标星、放进分类、复制路径给 AI、移到废纸篓都在" \
  "['打开', '标星', '放进分类', '复制路径给 AI', '移到废纸篓'].every((word) => $cap_items.includes(word))"
print -r -- "· 列表右键菜单：$(ev "$cap_items")"
cap_shot 右键菜单
ev "$cap_escape" >/dev/null
expect "Esc 收起菜单" "$cap_items === ''"
cap_more="[...document.querySelectorAll('.detail-pane .tb-right .cap-button')].find((one) => one.getAttribute('aria-label') === '更多')"
ev "$cap_more.click(); true" >/dev/null
expect "详情工具栏的「更多」：有「导出」" "$cap_items.includes('导出')"
print -r -- "· 详情「更多」菜单：$(ev "$cap_items")"
cap_shot 更多菜单
ev "$cap_escape" >/dev/null
expect "Esc 收起菜单" "$cap_items === ''"
ev "window.dispatchEvent(new KeyboardEvent('keydown', { key: 'k', code: 'KeyK', metaKey: true, bubbles: true, cancelable: true })); true" >/dev/null
expect "⌘K 对开着的这篇网页能做事：有标星" "document.querySelector('.command-palette')?.textContent.includes('标星') === true"
cap_shot 命令面板
ev "$cap_escape" >/dev/null
expect "Esc 收起 ⌘K" "!document.querySelector('.command-palette .command-input')"
ev "window.dispatchEvent(new KeyboardEvent('keydown', { key: 's', code: 'KeyS', bubbles: true, cancelable: true })); true" >/dev/null
for _ in {1..50}; do
  cap_starred=$(curl -s "http://127.0.0.1:$agent_port/v1/items?source=web&limit=20&starred=1" \
    | python3 -c "import json, sys; print(any(one['id'] == $cap_id for one in json.load(sys.stdin)['items']))")
  [[ $cap_starred == True ]] && break; sleep 0.1
done
[[ $cap_starred == True ]] || { print -r -- "✗ 按 S 标星，后台没记下"; exit 1; }
print -r -- "✓ 快捷键 S 给网页标星，后台记下了"
check "详情下面的信息里有「为什么收」" "document.querySelector('.detail-pane').textContent.includes('为什么收')"

# —— 设置「收集」的来源总表里「网页」一行
ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
expect "打开设置" "!!document.querySelector('.sb [data-tab=收集]')"
ev "document.querySelector('.sb [data-tab=收集]').click(); true" >/dev/null
expect "设置「收集」的来源总表里有「网页」一行" "document.querySelector('.settings [data-source=web] .set-label')?.textContent === '网页'"
ev "document.querySelector('.settings [data-source=web]').scrollIntoView({ block: 'center' }); true" >/dev/null
cap_shot 下载媒体一行

# 回到后面几段开头要的样子：列表回到 X，设置开在「备份」
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "回到列表" "!!document.querySelector('.sb-nav [data-source=x]')"
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('[data-row=article]')"
ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
expect "回到设置" "!!document.querySelector('.sb [data-tab=备份]')"
ev "document.querySelector('.sb [data-tab=备份]').click(); true" >/dev/null
expect "回到设置「备份」" "document.querySelector('.list-pane .tb-h')?.textContent === '备份'"
