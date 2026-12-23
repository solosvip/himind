# 插件检查的公众号短文（公众号这条线第 08 张；公众号端到端.sh 里 source 进来，用它的 wechat_open、wechat_state 这些）。
# 短文只有字：没有标题下面那一行，按钮放在正文后面时间那一行的最后（2026-12-15 用户选的）；字从页面上那一块取，后台照普通图文的样子写原版。
# 仿的短文页照用户给的真短文（2026-12-15）：字和时间那一行是页面读完以后才画的、还会重画，公众号名、头像只在 cgiDataNew 里。
wechat_open /s/TextPost
wechat_button=".rich_media_meta_area_extra > .himind-save-button"
wechat_state default
ab wait --fn "window.fakeShareDrawn === 2" >/dev/null
check "公众号短文：按钮跟在正文后面时间那一行最后一项有字的后面，离字和各项之间一样远、中线对齐，这一行不变高；微信重画了这一行照样在（防：页面读完时那一行还没画、找不到地方就不放按钮）" \
  "HimindWechatChecks.sharePlaced()"
act click "$wechat_button"
wechat_state saved
toast_has "已保存「虚构公众号」的短文"
saved_on_backend "MzkxMjM0NTY3OA==_2247480100_1" <<'PY'
import json, sys
raw = json.load(open(sys.argv[1]))[sys.argv[2]]["raw"]
account = raw["account"]
assert account["name"] == "虚构公众号" and account["avatar"] == "https://mmbiz.qpic.cn/fake/avatar.png" and account["user_name"] == "gh_fake000001", \
    ("防：新样子的页面上没有公众号名那一栏、头像编号不写 var，取不到", account)
assert raw["type"] == "text" and raw["title"] == "今天只说一件事：", ("防：短文当普通图文存、拿整段字当标题", raw["type"], raw["title"])
assert raw["text"] == "今天只说一件事：\n短文也能存进 himind。\n\n第二段 & 符号 <不是标签>。", ("防：字丢了分段、符号被转义", raw["text"])
assert raw["url"] == "https://mp.weixin.qq.com/s/FakeTextPost01", ("防：原文链接不是这一条的", raw["url"])
PY
print -r -- "✓ 公众号短文：点了存下，提示说存的是短文；${backend_name}收到的字分段都在、标题是第一行，公众号名、头像、编号都在"
if [[ -n $real ]]; then
  python3 - "$library" <<'PY'
import json, sys
from pathlib import Path
folders = [f for f in Path(sys.argv[1]).glob("收藏/公众号/@虚构公众号/*/")
           if json.loads((f / ".原始数据.json").read_text(encoding="utf-8"))["article"]["type"] == "text"]
assert len(folders) == 1, folders
text = (folders[0] / "内容.md").read_text(encoding="utf-8")
for line in ["# 今天只说一件事：", "今天只说一件事：\n短文也能存进 himind。\n\n第二段 & 符号 \\<不是标签>。"]:
    assert line in text, (line, text)
page = (folders[0] / "原版.html").read_text(encoding="utf-8")
for part in ['id="js_content"', "今天只说一件事：<br", "第二段 &amp; 符号 &lt;不是标签&gt;。", ".share_text { font-size: 17px; }"]:
    assert part in page, (part, page)
assert "<script" not in page and "外层：" not in page, page
PY
  print -r -- "✓ 真后台收下短文：内容.md 里字和分段都在；原版.html 照普通图文的样子写，字、页面的样式都在，符号没被当成标签"
fi
wechat_button="#meta_content > .himind-save-button"
