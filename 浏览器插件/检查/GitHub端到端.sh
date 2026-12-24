# GitHub 的项目主页（GitHub这条线第 02 张；跑检查.sh 引进来，用它的浏览器、后台和核对的几个小函数）。仿的 GitHub 上真点小圆钮：
# 项目主页存成 GitHub 的一个项目，议题、个人主页、读不出编号的照旧存成网页；站内跳转以后存的是眼前这个；登录凭证、看的人是谁不交。
source "$here/点小圆钮.sh"
github_base="http://127.0.0.1:$github_port"
github_key="127.0.0.1:$github_port"
github_lamp=900100200
github_other=900100201
node "$here/仿GitHub页面.mjs" "$github_port" >"$work/github.log" 2>&1 &
github_pid=$!
wait_url "$github_base/made-up-author" "仿 GitHub 页面" "$work/github.log"
# 小圆钮现在管的是哪一个：$1 是来源，$2 是编号
github_on() {
  ab wait --fn "$web_button?.dataset.himindSource === '$1' && $web_button.dataset.himindId === '$2'" >/dev/null && return
  print -r -- "✗ 小圆钮管的不是 $1 的 $2：$(ab eval "$web_button?.dataset.himindSource + ' ' + $web_button?.dataset.himindId")"
  return 1
}
# 右边的「语言」晚一点才显示出来
github_ready() { ab wait --fn "!!document.querySelector('a[href*=\"/search?l=\"]')" >/dev/null }

ab open "$github_base/made-up-author/tiny-lamp#readme" >/dev/null
github_on github $github_lamp
web_state default
github_ready
web_click
web_state saved
web_toast "已保存项目「tiny-lamp」"
saved_on_backend "$github_base" <<'PY'
import json, sys
import xml.etree.ElementTree as ET
saved, base = json.load(open(sys.argv[1])), sys.argv[2]
one = saved["900100200"]
raw = one["raw"]
text = json.dumps(one, ensure_ascii=False)
assert one["source"] == "github" and one["root"].get("kind", "project") == "project", one["root"]
assert "FAKE-CSRF" not in text and "the-one-who-looks" not in text, "登录凭证、看的人是谁交出去了：" + text
allowed = set("id owner owner_id name avatar description website topics language license stars forks archived fork cover readme".split())
assert set(raw) == allowed, set(raw) ^ allowed
assert [raw["owner"], raw["owner_id"], raw["name"], raw["description"]] == ["made-up-author", "7001", "tiny-lamp", "一盏编出来的小台灯"], raw
assert [raw["website"], raw["topics"], raw["license"]] == ["https://lamp.example.com", ["lamp", "command-line"], "MIT"], raw
assert [raw["language"], raw["stars"], raw["forks"], raw["archived"], raw["fork"]] == ["Swift", 1234, 56, False, False], raw
assert raw["cover"] == base + "/cover/900100200.png" and raw["avatar"].startswith(base + "/u/7001.png"), raw
body = ET.fromstring(raw["readme"])
assert body.tag.endswith("article") and "先装上，再开灯" in raw["readme"] and "onclick" not in raw["readme"] and "@click" not in raw["readme"], raw["readme"]
PY
print -r -- "✓ GitHub 的项目主页：小圆钮存成一个项目，资料、说明书、封面都交到了；页面里夹着的登录凭证、看的人是谁一样没交；说明书后台读得懂"

ab eval "void visit('/another-made-up/wechat-lamp')" >/dev/null
github_on github $github_other
web_state default
github_ready
web_click
web_state saved
web_toast "已保存项目「wechat-lamp」"
saved_on_backend <<'PY'
import json, sys
raw = json.load(open(sys.argv[1]))["900100201"]["raw"]
assert raw["name"] == "wechat-lamp" and raw["owner"] == "another-made-up" and raw["language"] == "Go" and raw["archived"] is True, raw
assert "这是另一盏灯的说明书" in raw["readme"] and "先装上" not in raw["readme"], raw["readme"]
PY
print -r -- "✓ 站内跳转到另一个项目（没整页刷新）：小圆钮跟着换，存下的是眼前这个"

ab eval "void visit('/another-made-up/wechat-lamp/issues/3')" >/dev/null
github_on web "$github_key/another-made-up/wechat-lamp/issues/3"
web_state default
web_click
web_state saved
ab eval "void visit('/another-made-up/wechat-lamp')" >/dev/null
github_on github $github_other
web_state saved
ab eval "void visit('/made-up-author')" >/dev/null
github_on web "$github_key/made-up-author"
web_state default
saved_on_backend "$github_key" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))
one = saved[sys.argv[2] + "/another-made-up/wechat-lamp/issues/3"]
assert one["source"] == "web" and sys.argv[2] + "/made-up-author" not in saved, list(saved)
PY
print -r -- "✓ 议题、个人主页照旧存成网页；回到存过的项目还是蓝勾（防：两个来源的按钮轮着出现，互相涂对方的）"

ab open "$github_base/made-up-author/tiny-lamp?tab=MIT-1-ov-file" >/dev/null
github_on github $github_lamp
web_state saved
web_click
web_toast "已重新抓取项目「tiny-lamp」"
saved_on_backend <<'PY'
import json, sys
one = json.load(open(sys.argv[1]))["900100200"]
assert one["action"] == "refresh" and "先装上，再开灯" in one["raw"]["readme"] and "许可证全文" not in one["raw"]["readme"], one["raw"]["readme"]
PY
print -r -- "✓ 正看着许可证那一页时重新抓取：说明书还是说明书，没被许可证换掉"

ab open "$github_base/made-up-author/no-number" >/dev/null
github_on web "$github_key/made-up-author/no-number"
web_click
web_state saved
saved_on_backend "$github_key" <<'PY'
import json, sys
one = json.load(open(sys.argv[1]))[sys.argv[2] + "/made-up-author/no-number"]
assert one["source"] == "web" and "页头没写编号的项目" in one["raw"]["content"], one
PY
print -r -- "✓ 读不出项目编号的（页面改版了）：存成网页，不报错，用户要存的没丢"
ab errors --json | python3 -c 'import json,sys; errors=json.load(sys.stdin)["data"]["errors"]; assert not errors, errors'
