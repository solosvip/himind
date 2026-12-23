# 全链路检查的一段：抖音（抖音这条线第 02 张）。跑检查.sh 拼进来跑（source），接在小红书后面，用它的 ev、check、expect、$work、$agent_port。
# 照插件第 2 版发的样子经本地接口存一条抖音视频（内容是编的，和 app/Tests/AgentTests/Support/FakeDouyin.swift 同一套字段），
# 在真窗口里看：侧栏出现「抖音」，排在小红书后面；点进去是视频卡片，一张卡片是这一条（标题、时长）；
# 自动打开的详情是视频详情（标题、简介），播放器放的是只带视频编号的那个地址；侧栏「抖音作者」一节列着这个人，点进去是他的视频。
# 检查上不了网：封面、视频都在抖音，画不出、放不了不要紧，这里看的是字、摆法和放哪个地址。看完回到 X，后面几段照旧。每个 ✓ 后面写着它防什么问题。
# 放不了的视频详情会把播放器换成「原视频已不可访问」（v0.4.623 起），播放器连同地址一起没了：点「抖音」之前先盯着详情里的播放器，
# 用过哪些地址都记下来（dySeen），看的是记下的，不赌检查抢在放不了之前看到（待定第 190 张：CI 挤的那回看晚了，播放器已经换掉）。
dy_play="https://www.douyin.com/aweme/v1/play/?video_id=v0200fg10000fake0000000000000001"
dy_saved=$(python3 - <<'PY' \
  | tee $work/收件-抖音.json \
  | curl -s -o $work/存-抖音.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data-binary @- "http://127.0.0.1:$agent_port/v1/collect"
import json
aweme_id, uid, sec_uid = "7700000000000000001", "100000000001", "MS4wLjABAAAAfakeAuthor0000000000000000000000001"
cover = {"url_list": ["https://p3-pc-sign.douyinpic.com/obj/tos-cn-i-dy/fakecover0001?x-expires=1798714800&x-signature=fake"], "width": 720, "height": 720}
addr = {"uri": "v0200fg10000fake0000000000000001", "url_list": ["https://v26-web.douyinvod.com/fake/?sign=1"], "width": 1080, "height": 1920,
        "data_size": 152168605}
video = {"play_addr": addr, "duration": 749310, "width": 1080, "height": 1920, "dynamic_cover": cover, "origin_cover": cover, "cover": cover}
def comment(cid, name, text, who="200000000001", replies=None):
    user = {"uid": who, "nickname": name, "avatar_thumb": {"url_list": ["https://p3-pc.douyinpic.com/aweme/100x100/fake-" + cid + ".jpeg"]}}
    return {"cid": cid, "text": text, "create_time": 1797339600, "digg_count": 768, "ip_label": "湖南", "user": user, "reply_comment": replies}
aweme = {"aweme_id": aweme_id, "item_title": "全链路检查的抖音视频", "desc": "全链路检查的抖音视频 全链路检查的简介。\n#露营", "create_time": 1797336000,
         "author": {"uid": uid, "sec_uid": sec_uid, "nickname": "全链路抖音博主", "avatar_thumb": {"url_list": ["https://p3-pc.douyinpic.com/fake-me.jpeg"]}},
         "statistics": {"digg_count": 34000, "comment_count": 2637, "share_count": 55}, "text_extra": [{"hashtag_name": "露营"}], "video": video}
comments = [comment("c1", "看山的人", "在哪个营地？", replies=[comment("c2", "全链路抖音博主", "浙江安吉的", who=uid)]), comment("c3", "路人", "猫好乖")]
url = "https://www.douyin.com/video/" + aweme_id
print(json.dumps({"version": 2, "source": "douyin", "action": "save", "page_url": url, "root": {"kind": "video", "id": aweme_id, "url": url},
                  "raw": {"aweme": aweme, "comments": comments}, "captured_at": "2026-12-17T01:00:00Z"}, ensure_ascii=False))
PY
)
[[ $dy_saved == 200 ]] || { print -r -- "✗ 经本地接口存抖音视频没存上（$dy_saved）：$(cat $work/存-抖音.txt)"; exit 1; }

expect "存了一条抖音视频：侧栏「收藏」里出现「抖音」，排在小红书后面（防：正式版里抖音还藏着，存进去看不到）" \
  "[...document.querySelectorAll('.sb-nav [data-source]')].map((one) => one.dataset.source).join() === 'x,wechat,xhs,douyin'"
ev "window.dySeen = []; new MutationObserver(() => document.querySelectorAll('.detail-pane .video-detail video').forEach((v) => { \
  const src = v.getAttribute('src'); if (src && !window.dySeen.includes(src)) window.dySeen.push(src); \
})).observe(document.body, { subtree: true, childList: true, attributes: true, attributeFilter: ['src'] }); true" >/dev/null
ev "document.querySelector('.sb-nav [data-source=douyin]').click(); true" >/dev/null
dy_card="document.querySelector('.list-pane .video-card')"
expect "点「抖音」：视频卡片，一张卡片是这一条，标题和时长 12:29 都对（防：后台给的那一行窗口读不成视频卡片，没标题、没时长）" \
  "document.querySelectorAll('.list-pane .video-card').length === 1 && $dy_card.querySelector('.card-title')?.textContent === '全链路检查的抖音视频' \
  && $dy_card.querySelector('.card-dur')?.textContent === '12:29'"
dy_detail="document.querySelector('.detail-pane .video-detail')"
expect "自动打开这一条：视频详情，标题、简介（标题后面那些，不写两遍）都对（防：详情要不到、照推文那一套画）" \
  "!!$dy_detail && $dy_detail.querySelector('.vd-title')?.textContent === '全链路检查的抖音视频' \
  && $dy_detail.querySelector('.vd-sum')?.textContent === '全链路检查的简介。\n#露营'"
expect "播放器放的是只带视频编号的那个地址，别的地址一个没用过（防：详情里放不了、点了只能去浏览器看；记成过两周就失效的带签名地址）" \
  "JSON.stringify(window.dySeen) === JSON.stringify(['$dy_play'])"
all_authors="document.querySelector('.sb-scope [data-scope=作者]')"
dy_author="document.querySelector('.list-pane .dir-row')"
expect "侧栏有「全部作者」那一行，写着一共 1 个（防：后台没记作者，侧栏里没处去）" \
  "$all_authors?.querySelector('.nav-row-label')?.textContent === '全部作者' && $all_authors.querySelector('.nav-row-count')?.textContent === '1'"
ev "$all_authors.click(); true" >/dev/null
expect "点进目录：列着这个人、存了 1 条（防：后台没按发视频的人记作者，按作者浏览是空的）" \
  "document.querySelectorAll('.list-pane .dir-row').length === 1 \
  && $dy_author.textContent.includes('全链路抖音博主') && $dy_author.textContent.includes('1')"
ev "$dy_author.querySelector('.dir-open').click(); true" >/dev/null
expect "点这个人：到他的视频，一张卡片是这一条（防：按作者浏览去不了、列出来是空的）" \
  "$all_authors.getAttribute('aria-current') === 'page' && document.querySelectorAll('.list-pane .video-card').length === 1"
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X：列表还是那些推文（防：抖音混进推文列表）" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('.video-card')"
