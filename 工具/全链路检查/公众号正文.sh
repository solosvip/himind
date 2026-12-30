# 全链路检查的一段：公众号原版外面那一圈，和公众号的一篇在真窗口里逐样点一遍（公众号这条线第 18 张）。
# 跑检查.sh 拼进来跑（source），接在 公众号.sh 后面，用它存的那一篇（$work/存.txt、$original_file、$wechat_item）。
# 原版那个文件不在了、写坏了：详情换成 内容.md 的正文，上面写「未保存原版，当前显示正文」；放回去再打开又是原版。
# 同一篇重新抓取、这回只有试读：内容.md 开头多一行，开着的详情自己标出来。
# 再逐样点：标星、放进分类、复制路径、关键词搜，都真的写进、查的是临时资料库。「打开原文」不点：会打开用户的浏览器，网页检查看交出去的地址。
wechat_folder=${original_file[1]:h}
note="document.querySelector('.detail-pane .detail-body:not(.detail-ghost) .original-above')"
words="document.querySelector('.detail-pane .detail-body:not(.detail-ghost) .article-text')"
to_wechat() {
  ev "document.querySelector('.sb-nav [data-source=wechat]').click(); true" >/dev/null
  expect "打开公众号" "document.querySelectorAll('[data-row=article]').length === 1"
}
to_x() {
  ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
  expect "回到 X" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('[data-row=article]')"
}
shows_text="$note?.textContent.includes('未保存原版，当前显示正文') \
&& $words?.textContent.includes('第 30 段：全链路检查的正文。') && !$frame"

mv $original_file[1] $work/原版.html
to_wechat
expect "原版那个文件不在：详情显示正文，上面写明「未保存原版，当前显示正文」（防：详情一块空白）" "$shows_text"
check "正文里没有 内容.md 开头那几行，标题只写一遍（防：来源、链接那几行排进了正文）" \
  "!$words.textContent.includes('https://mp.weixin.qq.com') \
&& [...$words.querySelectorAll('h1, h2, h3, p')].filter((one) => one.textContent.trim() === '全链路检查的公众号文章').length === 1"
to_x
printf '\xff\xfe\x00写坏了' > $original_file[1]
to_wechat
expect "原版那个文件写坏了、读不出来：也显示正文（防：只认文件在不在，坏的照样空白）" "$shows_text"
to_x
mv -f $work/原版.html $original_file[1]
to_wechat
expect "放回去再打开：又是原版，上面什么都不写" "$frame?.hasAttribute('data-sized') && !$note"

# 同一篇重新抓取，这回是没买的付费文章
post_json() { curl -s -X POST -H 'Content-Type: application/json' "$@"; }
python3 - $work/收件.json <<'PY' | post_json -o $work/存.txt -w '%{http_code}' --data-binary @- "$collect_url" >$work/试读.txt
import json, sys
capture = json.load(open(sys.argv[1], encoding="utf-8"))
capture["raw"]["trial"] = True
capture["action"] = "refresh"  # 点了已存过的：重新抓取
capture["captured_at"] = "2026-12-06T02:00:00Z"
print(json.dumps(capture, ensure_ascii=False))
PY
[[ $(<$work/试读.txt) == 200 ]] || { print -r -- "✗ 试读的那一回没存上（$(<$work/试读.txt)）：$(cat $work/存.txt)"; exit 1; }
grep -qx '付费: 仅保存了试读部分' "$wechat_folder/内容.md" || { print -r -- "✗ 内容.md 开头没写只存了试读部分"; exit 1; }
expect "同一篇重新抓取、这回只有试读：开着的详情自己标出来，原版照看（防：要关掉再点开才看到）" \
  "$note?.textContent.includes('付费文章，仅保存了试读部分') && !!$frame"

# —— 逐样点
pressed() { print -r -- "$article_row.querySelector('[data-act=$1]').getAttribute('aria-pressed') === 'true'"; }
ev "$article_row.querySelector('[data-act=star]').click(); true" >/dev/null
expect "标星：行上亮了" "$(pressed star)"
wechat_counts() {
  curl -s "http://127.0.0.1:$agent_port/v1/items/tallies" | python3 -c '
import json, sys
print(next(one for one in json.load(sys.stdin)["sources"] if one["source"] == "wechat")[sys.argv[1]])' $1
}
[[ $(wechat_counts starred) == 1 ]] || { print -r -- "✗ 标星没记进资料库"; exit 1; }
ev "$article_row.querySelector('[data-act=cat]').click(); true" >/dev/null
expect "点「放进分类」：挑分类的面板开了" "!!document.querySelector('.panel input')"
ev "($type_into)('.panel input', '全链路分类'); true" >/dev/null
pick_row="[...document.querySelectorAll('.panel .pick-row')].find((one) => one.textContent.includes('全链路分类'))"
expect "打一个没有的名字：有一行能新建它" "!!$pick_row"
ev "$pick_row.click(); true" >/dev/null
expect "放进分类：行上、详情最底下那一条都写着（防：文章放不进分类）" \
  "$(pressed cat) && document.querySelector('.detail-pane .detail-body:not(.detail-ghost) .info-bar').textContent.includes('全链路分类')"
[[ $(wechat_counts unsorted) == 0 ]] || { print -r -- "✗ 放进分类没记进资料库"; exit 1; }
# 小面板只听 document 上的按键：发在它的输入框里（照人按的那样冒上去）。发在 window 上面板收不到，主界面接走、关掉的是详情，
# 下面要点的那颗按钮过一小会儿就跟着拿掉了，机器一忙点的时候已经没了（待定 208）
escape="new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true })"
ev "document.querySelector('.panel input').dispatchEvent($escape); true" >/dev/null
expect "按 Esc：只关挑分类的面板，详情还开着" \
  "!document.querySelector('.panel:not([data-leaving])') && !!document.querySelector('.win:not([data-detail=none])') && !!$copy_button"
pasteboard "\$.NSPasteboard.pasteboardWithName('$bundle_id').clearContents" >/dev/null
# 行上只留标星、放进分类、「更多」；复制路径点详情最底下那一颗（跑检查.sh 的 copy_button）
ev "$copy_button.click(); true" >/dev/null
copied=""
for _ in {1..50}; do
  copied=$(pasteboard "const s = ObjC.unwrap(\$.NSPasteboard.pasteboardWithName('$bundle_id').stringForType(\$.NSPasteboardTypeString)); \
s === undefined ? '' : s")
  [[ -n $copied ]] && break
  sleep 0.1
done
[[ $copied == $wechat_folder/内容.md && -f $copied ]] || {
  print -r -- "✗ 复制路径给 AI：剪贴板里是「$copied」，要的是 $wechat_folder/内容.md"
  exit 1
}
print -r -- "✓ 复制路径给 AI：剪贴板里是这一篇 内容.md 的完整路径"
ev "($press)('KeyF', 'f'); true" >/dev/null
expect "按 ⌘F：底下的框开了，在公众号里搜" "!!document.querySelector('.askbar[data-on] input')"
ev "($type_into)('.askbar[data-on] input', '第 30 段'); true" >/dev/null
sleep 0.5
enter="new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', bubbles: true, cancelable: true })"
ev "document.querySelector('.askbar[data-on] input').dispatchEvent($enter); true" >/dev/null
expect "搜正文最后一段的字：搜到这一篇（防：公众号只搜得到标题，正文没进搜索）" \
  "!document.querySelector('.askbar[data-on]') && !!document.querySelector('.list-pane .tb [aria-label^=\"返回\"]') \
&& document.querySelectorAll('[data-row=article]').length === 1"
to_x
# 后面几段照旧：星标、分类都拿掉（经资料库的接口：窗口自己删分类那条路网页检查看过）
new_category=$(curl -s "http://127.0.0.1:$agent_port/v1/categories" | python3 -c '
import json, sys
print(next(one["id"] for one in json.load(sys.stdin)["categories"] if one["name"] == "全链路分类"))')
post_json -o /dev/null -d "{\"id\":$new_category}" "http://127.0.0.1:$agent_port/v1/categories/delete"
post_json -o /dev/null -d "{\"ids\":[$wechat_item],\"starred\":false}" "http://127.0.0.1:$agent_port/v1/items/mark"
[[ $(wechat_counts starred) == 0 && $(wechat_counts unsorted) == 1 ]] || { print -r -- "✗ 星标、分类没拿掉，后面几段会受影响"; exit 1; }
