# 插件检查的公众号小绿书（公众号这条线第 08 张；公众号端到端.sh 里 source 进来，用它的 wechat_open、wechat_state 这些）。
# 小绿书是图片分享：没有标题下面那一行，按钮放在正文后面时间那一行的最后（2026-12-15 用户选的）；图从页面脚本里取，字从页面上那一块取，后台不写原版。
# 仿的小绿书页照用户给的真小绿书（2026-12-15）：字和时间那一行是页面读完以后才画的、还会重画，公众号名、头像只在 cgiDataNew 里。
wechat_open /s/Picture
wechat_button=".rich_media_meta_area_extra > .himind-save-button"
wechat_state default
ab wait --fn "window.fakeShareDrawn === 2" >/dev/null
check "公众号小绿书：按钮跟在正文后面时间那一行最后一项有字的后面，离字和各项之间一样远、中线对齐，这一行不变高；微信重画了这一行照样在（防：页面读完时那一行还没画、找不到地方就不放按钮）" \
  "HimindWechatChecks.sharePlaced()"
act click "$wechat_button"
wechat_state saved
toast_has "已保存「虚构公众号」的小绿书"
saved_on_backend "MzkxMjM0NTY3OA==_2247480200_1" <<'PY'
import json, sys
raw = json.load(open(sys.argv[1]))[sys.argv[2]]["raw"]
account = raw["account"]
assert account["name"] == "虚构公众号" and account["avatar"] == "https://mmbiz.qpic.cn/fake/avatar.png" and account["user_name"] == "gh_fake000001", \
    ("防：新样子的页面上没有公众号名那一栏、头像编号不写 var，取不到", account)
assert raw["type"] == "picture" and raw["title"] == "周末", ("防：小绿书当别的存、标题不对", raw["type"], raw["title"])
assert raw["pictures"] == [{"url": "https://mmbiz.qpic.cn/fake/pic-1.jpg", "width": 1080, "height": 1440},
                           {"url": "https://mmbiz.qpic.cn/fake/pic-2.jpg", "width": 0, "height": 0}], ("防：图丢了、水印当一张、http 没换", raw["pictures"])
assert raw["text"] == "周末去看海。\n第二行 & <好天气>。", ("防：字丢了分行、符号被转义", raw["text"])
assert raw["url"] == "https://mp.weixin.qq.com/s/FakePicture01", ("防：原文链接不是这一条的", raw["url"])
PY
print -r -- "✓ 公众号小绿书：点了存下，提示说存的是小绿书；${backend_name}收到两张图（套着的水印不算）和字，公众号名、头像、编号都在"
if [[ -n $real ]]; then
  python3 - "$library" <<'PY'
import json, sys
from pathlib import Path
# 小绿书单独成一类（公众号这条线第 19 张）：放在 收藏/小绿书/ 里，公众号里没有它
folders = list(Path(sys.argv[1]).glob("收藏/小绿书/@虚构公众号/*/"))
assert len(folders) == 1, folders
assert not [f for f in Path(sys.argv[1]).glob("收藏/公众号/@虚构公众号/*/")
            if json.loads((f / ".原始数据.json").read_text(encoding="utf-8"))["article"]["type"] == "picture"], "小绿书还放在公众号里"
text = (folders[0] / "内容.md").read_text(encoding="utf-8")
assert "\n来源: 小绿书\n" in text, text
part = "# 周末\n\n![](https://mmbiz.qpic.cn/fake/pic-1.jpg)\n\n![](https://mmbiz.qpic.cn/fake/pic-2.jpg)\n\n周末去看海。\n第二行 & \\<好天气>。"
assert part in text, text
assert not (folders[0] / "原版.html").exists(), "小绿书多写了一份原版"
PY
  print -r -- "✓ 真后台收下小绿书：放在「收藏/小绿书」里、不在公众号里；内容.md 写来源小绿书，图在上、字在下；没有原版.html"
fi
wechat_button="#meta_content > .himind-save-button"
