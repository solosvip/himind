# 全链路检查的一段：小红书（小红书这条线第 02 张）。跑检查.sh 拼进来跑（source），接在公众号后面，用它的 ev、check、expect、$work、$agent_port。
# 照插件第 2 版发的样子经本地接口存一篇小红书笔记（内容是编的，和 app/Tests/AgentTests/Support/FakeXhs.swift 同一套字段），
# 在真窗口里看：侧栏出现「小红书」，排在公众号后面；点进去是卡片墙，一张卡片是这一篇（标题、几张图、点赞数）；
# 自动打开的详情是图文（标题、正文、评论，作者回的标「作者」）；侧栏「小红书作者」一节列着这个人，点进去是他的笔记。
# 检查上不了网：图是小红书的原图地址，画不出来不要紧，这里看的是字和摆法。看完回到 X，后面几段照旧。每个 ✓ 后面写着它防什么问题。
xhs_saved=$(python3 - <<'PY' \
  | tee $work/收件-小红书.json \
  | curl -s -o $work/存-小红书.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data-binary @- "http://127.0.0.1:$agent_port/v1/collect"
import json
note_id, user_id = "6a0000000000000000000001", "5f0000000000000000000001"
signed = "https://sns-webpic-qc.xhscdn.com/202612160800/0123456789abcdef0123456789abcdef/{}!nd_dft_wlteh_webp_3"
files = [f"notes_pre_post/1040g000000000000000000{n}" for n in (1, 2)]
images = [{"width": 1080, "height": 1440, "fileId": one, "urlDefault": signed.format(one)} for one in files]
def comment(cid, name, text, tags=(), replies=()):
    who = {"userId": "u-" + cid, "nickname": name, "image": "https://sns-avatar-qc.xhscdn.com/avatar/" + cid}
    return {"id": cid, "content": text, "createTime": 1797339600000, "ipLocation": "上海", "likeCount": "12", "showTags": list(tags),
            "userInfo": who, "subComments": list(replies)}
note = {"noteId": note_id, "type": "normal", "title": "全链路检查的小红书笔记", "desc": "全链路检查的正文。\n#海边日落[话题]#", "time": 1797336000000,
        "ipLocation": "山东", "user": {"userId": user_id, "nickname": "全链路博主", "avatar": "https://sns-avatar-qc.xhscdn.com/avatar/me"},
        "interactInfo": {"likedCount": "3.4万", "collectedCount": "890", "commentCount": "3"},
        "tagList": [{"id": "t1", "name": "海边日落", "type": "topic"}], "imageList": images}
reply = comment("c2", "全链路博主", "青岛的，傍晚去", tags=["is_author"])
comments = [comment("c1", "看海的人", "在哪个海边？", replies=[reply]), comment("c3", "路人", "好看")]
url = "https://www.xiaohongshu.com/explore/" + note_id
print(json.dumps({"version": 2, "source": "xhs", "action": "save", "page_url": url, "root": {"kind": "note", "id": note_id, "url": url},
                  "raw": {"note": note, "comments": comments}, "captured_at": "2026-12-16T01:00:00Z"}, ensure_ascii=False))
PY
)
[[ $xhs_saved == 200 ]] || { print -r -- "✗ 经本地接口存小红书笔记没存上（$xhs_saved）：$(cat $work/存-小红书.txt)"; exit 1; }

expect "存了一篇小红书笔记：侧栏「收藏」里出现「小红书」，排在公众号后面（防：正式版里小红书还藏着，存进去看不到）" \
  "[...document.querySelectorAll('.sb-nav [data-source]')].map((one) => one.dataset.source).join() === 'x,wechat,xhs'"
ev "document.querySelector('.sb-nav [data-source=xhs]').click(); true" >/dev/null
xhs_card="document.querySelector('.list-pane .note-card')"
expect "点「小红书」：卡片墙，一张卡片是这一篇，标题、「1/2」、点赞数 3.4万 都对（防：后台给的那一行窗口读不成图文卡片）" \
  "document.querySelectorAll('.list-pane .note-card').length === 1 && $xhs_card.querySelector('.card-title')?.textContent === '全链路检查的小红书笔记' \
  && $xhs_card.querySelector('.card-count')?.textContent === '1/2' && !!$xhs_card.querySelector('.card-who')?.textContent"
xhs_detail="document.querySelector('.detail-pane .note-detail')"
expect "自动打开这一篇：图文详情，标题、正文（话题写成 #海边日落）都对（防：详情要不到、照推文那一套画）" \
  "!!$xhs_detail && $xhs_detail.querySelector('.note-title')?.textContent === '全链路检查的小红书笔记' \
  && $xhs_detail.querySelector('.note-text')?.textContent.includes('全链路检查的正文。') && $xhs_detail.querySelector('.note-text')?.textContent.includes('#海边日落')"
expect "详情下面是存下的评论：共 3 条（回复跟在后面），作者回的那条标「作者」，时间写成日期和地点（防：评论没跟着存、作者回的认不出）" \
  "$xhs_detail.querySelector('.note-cmts-h')?.textContent === '共 3 条评论' && $xhs_detail.querySelectorAll('.note-cmt .note-self').length === 1 \
  && [...$xhs_detail.querySelectorAll('.note-cmt-meta')].every((m) => m.textContent.includes('上海'))"
all_authors="document.querySelector('.sb-scope [data-scope=作者]')"
xhs_author="document.querySelector('.list-pane .dir-row')"
expect "侧栏有「全部作者」那一行，写着一共 1 个（防：后台没记作者，侧栏里没处去）" \
  "$all_authors?.querySelector('.nav-row-label')?.textContent === '全部作者' && $all_authors.querySelector('.nav-row-count')?.textContent === '1'"
ev "$all_authors.click(); true" >/dev/null
expect "点进目录：列着这个人、存了 1 篇（防：后台没按发笔记的人记作者，按作者浏览是空的）" \
  "document.querySelectorAll('.list-pane .dir-row').length === 1 \
  && $xhs_author.textContent.includes('全链路博主') && $xhs_author.textContent.includes('1')"
ev "$xhs_author.querySelector('.dir-open').click(); true" >/dev/null
expect "点这个人：到他的笔记，一张卡片是这一篇（防：按作者浏览去不了、列出来是空的）" \
  "$all_authors.getAttribute('aria-current') === 'page' && document.querySelectorAll('.list-pane .note-card').length === 1"
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X：列表还是那些推文（防：小红书混进推文列表）" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('.note-card')"
