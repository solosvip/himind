# 全链路检查的一段：存一篇正文里带图的公众号、下好图，给 公众号恢复.sh 用。跑检查.sh 拼进来跑（source），接在 备份准备.sh 前面：
# 它头一回备份就把这张图带上，不用为这张图另备份一回。只经本地接口，不碰窗口。
# 用跑检查.sh 的 $work、$library、$agent_port、$media_port；留下 $article_id、$picture（资料库里那张图）、$work/公众号找回前（它的一份拷贝）。
cp $work/图/photo.jpg $work/图/公众号图.jpg
wechat_restore=$(python3 - "http://127.0.0.1:$media_port/photo.jpg" "http://127.0.0.1:$media_port/公众号图.jpg" <<'PY' \
  | curl -s -o $work/存.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data-binary @- "http://127.0.0.1:$agent_port/v1/collect"
import json, sys
cover, picture = sys.argv[1:3]
biz, mid, idx = "MzkxMjM0NTY3OA==", "2247480002", "1"
paragraphs = lambda first, last: "".join(f"<p>第 {n} 段：全链路检查的正文。</p>" for n in range(first, last))
# 正文中间一张图，照微信记着原图的高宽比和宽（图/photo.jpg 是 600×400）；整页按 XHTML 读，图要自闭合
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
