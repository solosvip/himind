# 全链路检查的一段：公众号原版里「从备份恢复」（待定第 154 张）。跑检查.sh 拼进来跑（source），接在 详情恢复.sh 后面：
# 设置开在「备份」、备份盘加好了。用跑检查.sh 的 ev、check、expect、$app、$work、$library、$agent_port、$media_port，备份.sh 的 $backup_disk、$backup_pw。
# 真窗口、真后台、真 restic 走一遍：存一篇正文里带图的公众号、下好图、立即备份；本机那张图不知怎么没了（不是在 himind 里删的），
# 再备份一回，后台比出来这张只剩备份里有；这时才头一回打开这一篇（和真的一样，没看过的不会在框里留着），原版里那张打不开，
# 框里那一段让它照原图的比例占位，窗口盖上「本机文件已丢失」和「从备份恢复」；点了，后台从备份盘取回，资料库里那张一个字节不差，
# 框里那张重新要（苹果的内核对要过、没要到的地址会不会再要一回，只有真窗口看得出）、载入了替换图才没——
# 框是另一个来源，窗口看不到框里面，替换图没了就是图真的回来了；整篇一样高（不跳）。最后列表回到 X、回到设置「备份」，后面几段照旧。
cp $work/图/photo.jpg $work/图/公众号图.jpg
wechat_restore=$(python3 - "http://127.0.0.1:$media_port/photo.jpg" "http://127.0.0.1:$media_port/公众号图.jpg" <<'PY' \
  | curl -s -o $work/存.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data-binary @- "http://127.0.0.1:$agent_port/v1/collect"
import json, sys
cover, picture = sys.argv[1:3]
biz, mid, idx = "MzkxMjM0NTY3OA==", "2247480002", "1"
paragraphs = lambda first, last: "".join(f"<p>第 {n} 段：全链路检查的正文。</p>" for n in range(first, last))
# 正文中间一张图，照微信记着原图的高宽比和宽（编图.swift 编的是 600×400）；整页按 XHTML 读，图要自闭合
body = paragraphs(1, 6) + f'<p><img src="{picture}" data-ratio="0.6666666666666666" data-w="600" style="width: 100%;"/></p>' + paragraphs(6, 21)
page = ('<html xmlns="http://www.w3.org/1999/xhtml"><head></head><body id="activity-detail" class="zh_CN"><div id="img-content" class="rich_media_wrp">'
        '<h1 class="rich_media_title" id="activity-name">全链路检查：图从备份找回的公众号文章</h1>'
        f'<div id="js_content" class="rich_media_content">{body}</div></div></body></html>')
raw = {"type": "article", "biz": biz, "mid": mid, "idx": idx, "sn": "0123456789abcdee", "title": "全链路检查：图从备份找回的公众号文章",
       "summary": "正文里的图从备份找回", "account": {"name": "全链路公众号", "avatar": "https://mmbiz.qpic.cn/fake/avatar.png",
       "user_name": "gh_fake000001", "alias": "fakeaccount"}, "author": "张三", "url": "https://mp.weixin.qq.com/s/FakeShortLink02",
       "cover": cover, "original": True, "page": page, "published": 1796263200}
print(json.dumps({"version": 2, "source": "wechat", "action": "save", "page_url": raw["url"],
                  "root": {"kind": "article", "id": f"{biz}_{mid}_{idx}", "url": raw["url"]},
                  "raw": raw, "captured_at": "2026-12-07T01:00:00Z"}, ensure_ascii=False))
PY
)
[[ $wechat_restore == 200 ]] || { print -r -- "✗ 存带图的公众号文章没存上（$wechat_restore）：$(cat $work/存.txt)"; exit 1; }
article_id=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["item_id"])' $work/存.txt)
# 公众号的图默认不自己下：和点「下载」一样叫后台下这一篇的
code=$(curl -s -o $work/下.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data "{\"ids\": [$article_id]}" \
  "http://127.0.0.1:$agent_port/v1/media/download")
[[ $code == 200 ]] || { print -r -- "✗ 叫后台下这一篇的图没成（$code）：$(cat $work/下.txt)"; exit 1; }
article_folder=$library/$(sqlite3 "file:$library/数据库/核心库.sqlite?mode=ro" "select folder from items where id = $article_id")
# 下好了，原版里那张改写成本机的（图片/2.…）
for _ in {1..100}; do
  kept=( $article_folder/图片/2.*(N) )
  (( ${#kept} == 1 )) && grep -q "图片/${kept[1]:t}" $article_folder/原版.html && break
  sleep 0.1
done
(( ${#kept} == 1 )) && grep -q "图片/${kept[1]:t}" $article_folder/原版.html \
  || { print -r -- "✗ 正文里那张图没下进资料库，或者原版里还不是本机的：$(ls $article_folder/图片 2>&1) $(grep -o '<img[^>]*>' $article_folder/原版.html)"; exit 1; }
picture=${kept[1]}
cp $picture $work/公众号找回前

# 两回备份：头一回带着这张图；第二回之前本机这张没了（不是在 himind 里删的），比出来只剩备份里有
# 最新那份是什么时候做的（清旧版本会让总份数不增，看最新那份换没换）
newest() {
  RESTIC_PASSWORD=$backup_pw "$app/Contents/MacOS/restic" --repo $backup_disk/himind备份 --cache-dir $work/restic缓存 snapshots --json 2>/dev/null \
    | python3 -c 'import json, sys; print(max((one["time"] for one in json.load(sys.stdin)), default=""))'
}
backup_now() {
  # 前一段从备份恢复完，后台自己接着备份一回，比对、清旧版本时按钮在忙、点了不算：等它空下来
  expect "$1：上一回备份做完了，「立即备份」点得了（检查自己的准备）" \
    "(() => { const b = document.querySelector('.settings [data-row=立即备份] button');
      return !!b && !b.disabled && b.getAttribute('aria-busy') !== 'true' && b.textContent.trim() === '立即备份'; })()"
  local before=$(newest)
  ev "document.querySelector('.settings [data-row=立即备份] button').click(); true" >/dev/null
  for _ in {1..200}; do [[ $(newest) > $before ]] && break; sleep 0.1; done
  [[ $(newest) > $before ]] || { print -r -- "✗ $1：点「立即备份」，备份盘里没多出新的一份（最新的还是 $before）"; exit 1; }
  expect "$1：写已完成" "document.querySelector('.settings [data-row=立即备份] .set-desc')?.textContent.endsWith(' · 已完成') === true
    && !document.querySelector('.settings [data-row=立即备份] button')?.disabled"
}
backup_now "存了带图的公众号再备份一回"
rm $picture
backup_now "本机那张没了再备份一回"
missing="select count(*) from backup_differences where kind = 'missing' and folder = (select folder from items where id = $article_id)"
for _ in {1..100}; do (( $(sqlite3 "file:$library/数据库/核心库.sqlite?mode=ro" $missing) > 0 )) && break; sleep 0.1; done
(( $(sqlite3 "file:$library/数据库/核心库.sqlite?mode=ro" $missing) > 0 )) || { print -r -- "✗ 本机那张没了，备份完后台没比出来只剩备份里有"; exit 1; }

ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "回到列表" "!!document.querySelector('.sb-nav [data-source=wechat]')"
ev "document.querySelector('.sb-nav [data-source=wechat]').click(); true" >/dev/null
frame="document.querySelector('.detail-pane .detail-body:not(.detail-ghost) iframe.original-page')"
tile="document.querySelector('.detail-pane .detail-body:not(.detail-ghost) .original-lost-image')"
expect "点「公众号」：自动打开新存的这一篇（检查自己的准备）" \
  "document.querySelector('[data-row=article][data-selected]')?.dataset.itemId === '$article_id' && !!$frame?.hasAttribute('data-sized')"
expect "原版里那张打不开：盖上「本机文件已丢失」，下面一颗「从备份恢复」（防：真窗口里框说的那张在哪收不到、后台没带只在备份里的，露个破图）" \
  "$tile?.querySelector('.picture-lost [role=img]')?.textContent === '本机文件已丢失'
    && $tile?.querySelector('.picture-lost button')?.textContent.trim() === '从备份恢复'"
check "替换图照原图的比例占着正文那一栏的宽（600×400）（防：占成一条线，取回来时下面的字整块跳）" \
  "(() => { const r = $tile.getBoundingClientRect(); return r.width > 300 && Math.abs(r.height - r.width * 2 / 3) <= 1; })()"
ev "window.__wxTall = $frame.getBoundingClientRect().height; $tile.querySelector('.picture-lost button').click(); true" >/dev/null
for _ in {1..300}; do [[ -e $picture ]] && break; sleep 0.1; done
cmp -s $picture $work/公众号找回前 || { print -r -- "✗ 点了「从备份恢复」，资料库里那张没回来，或者和丢之前的不一样：$(ls -l $picture 2>&1)"; exit 1; }
print -r -- "✓ 点了「从备份恢复」：后台从备份盘取回这张，和丢之前一个字节不差（防：只改了界面、后台没去取，或者取错了一份）"
expect "框里那张重新要到、载入了，替换图才没（防：苹果的内核记着这个地址要不到，不再要，替换图一直盖着、要关掉再打开才看得到）" "!$tile"
check "取回来以后整篇一样高（防：占位和图不一样大，下面的字整块跳）" "Math.abs($frame.getBoundingClientRect().height - window.__wxTall) <= 1"
rm $work/图/公众号图.jpg $work/公众号找回前
# 列表回到 X：后面几段回到列表时照 X 的看
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('[data-row=article]')"
ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
expect "回到设置" "!!document.querySelector('.sb [data-tab=备份]')"
ev "document.querySelector('.sb [data-tab=备份]').click(); true" >/dev/null
expect "回到设置「备份」" "document.querySelector('.list-pane .tb-h')?.textContent === '备份'"
