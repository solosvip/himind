# 插件检查的哔哩哔哩那一段（哔哩哔哩这条线第 03 张；跑检查.sh 在 YouTube 那一段后面 source 进来，用它的浏览器、后台和 check、act、
# toast_has、saved_on_backend 这些小函数）。仿哔哩哔哩视频页上真点：视频下面那一排「分享」后面一格「保存」，和那四个一样大、一样的间距
# （用户在小样里定的）；窄得放不下带字的一格时只留图标。点了交给后台的是页面上那一份里用得上的几样（和 app/Tests/Samples/BiliCollect.json 一样）。
# 登录着有字幕的带上在看的那一集的字幕，真没有、网页没登录的各记各的。滚到评论区、点开回复以后再存，带上显示出来的评论。单个视频、多集、合集里的一条、换视频、老的 av 号链接，存下的都是眼前那一条；网页接管那一排以前不放；番剧页不放。
# 设置里开着自动保存时打开一条就存，换到下一条也存，封面上路过的不存。首页、搜索结果的封面在 哔哩哔哩封面端到端.sh。
node "$here/仿哔哩哔哩页面.mjs" "$bili_port" >"$work/bili-page.log" 2>&1 &
bili_pid=$!
wait_url "http://127.0.0.1:$bili_port/" 仿哔哩哔哩页面 "$work/bili-page.log"
bili_samples="$repo/app/Tests/Samples/BiliCollect.json"
bili_one=BV1Fake00001
bili_parts=BV1Fake00002
bili_season=BV1Fake00003
bili_row='.video-toolbar-left-main > .himind-save-button'
bili_open() {
  ab open "http://127.0.0.1:$bili_port$1" >/dev/null
  ab wait --fn "window.biliReady !== undefined" >/dev/null
}
bili_state() {
  ab wait --fn "document.querySelector('$bili_row')?.dataset.state === '$1'" >/dev/null || {
    local got
    got=$(ab eval "document.querySelector('$bili_row')?.dataset.state + ' / ' + document.getElementById('himind-toast')?.textContent")
    print -r -- "✗ 等哔哩哔哩的按钮变成 $1 超时，实际：$got"
    return 1
  }
}
# 按钮的颜色 0.2 秒变过去：存好、停上去以后要量颜色的，等它变完（机器快时几步走下来还没变完，量到的是半路的蓝）
bili_settled() { ab wait --fn "document.querySelector('$bili_row').getAnimations({ subtree: true }).length === 0" >/dev/null }
bili_on() { ab wait --fn "document.querySelector('$bili_row')?.dataset.himindId === '$1'" >/dev/null }
# 带字的一格：紧跟在分享后面，和分享那一格一样宽（92）、隔 8、一样高、顶对齐；图标 28、贴着格子左边、离字 8；字是「保存」，
# 字体、基线和旁边那几项的数一样；颜色是 $1（没存过的和旁边一样灰，存过的是哔哩哔哩的蓝）
bili_aligned() {
  print -r -- "(() => { const share = document.querySelector('.video-share-wrap').parentElement; const mine = share.nextElementSibling;
  if (!mine?.classList.contains('himind-save-button')) return 'not-after-share';
  const fav = share.previousElementSibling.getBoundingClientRect(), a = share.getBoundingClientRect(), b = mine.getBoundingClientRect();
  const icon = mine.querySelector('svg').getBoundingClientRect(), words = mine.querySelector('.himind-save-caption');
  const theirs = document.querySelector('.video-like .video-toolbar-item-text'), w = words.getBoundingClientRect(), t = theirs.getBoundingClientRect();
  const got = { width: [b.width, a.width], gap: [b.left - a.right, a.left - fav.right], top: b.top - a.top, height: [b.height, a.height],
    icon: [icon.width, icon.height, icon.left - b.left, w.left - icon.right], words: words.textContent, text: [w.top - t.top, w.height - t.height],
    font: getComputedStyle(words).font === getComputedStyle(theirs).font, color: getComputedStyle(words).color };
  const near = (x, y) => Math.abs(x - y) < 0.5;
  return (got.width.every((one) => one === 92) && got.gap.every((one) => near(one, 8)) && near(got.top, 0) && got.height.every((one) => one === 28)
    && got.icon[0] === 28 && got.icon[1] === 28 && near(got.icon[2], 0) && near(got.icon[3], 8) && got.words === '保存'
    && got.text.every((one) => near(one, 0)) && got.font && got.color === '$1') || JSON.stringify(got); })()"
}

# 一、番剧页不放
bili_open "/bangumi/play/ep1"
sleep 1
check "哔哩哔哩：番剧页长着一样的那一排，不放按钮（防：点了才说不收）" "!document.querySelector('.himind-save-button')"

# 二、网页还没接管那一排：不往里插；接管了才放
bili_open "/video/$bili_one?mounted=0"
sleep 1
check "哔哩哔哩：网页还没接管那一排时不放（防：抢在前面插东西，整页错乱）" "!document.querySelector('.himind-save-button')"
ab eval "window.biliMount()" >/dev/null
bili_on "$bili_one"
check "哔哩哔哩：接管以后按钮在「分享」后面，只放一个" "document.querySelectorAll('.himind-save-button').length === 1"
check "哔哩哔哩：左边那一组还是四格那么宽（防：真站缩窗时看它变宽，就把「稿件举报」「记笔记」藏起来）" \
  "document.querySelector('.video-toolbar-left').getBoundingClientRect().width === 400"
check "哔哩哔哩：按钮和旁边四个一样：格子一样宽、隔 8、顶对齐，图标 28、离字 8，字是「保存」、字体颜色基线和旁边的数一样" "$(bili_aligned 'rgb(97, 102, 109)')"
act hover "$bili_row"
ab wait --fn "document.getElementById('himind-tooltip')?.style.visibility === 'visible'" >/dev/null
bili_settled
check "哔哩哔哩：指上去图标和字变哔哩哔哩的蓝、没有底色，悬停说明「保存到 himind」" \
  "getComputedStyle(document.querySelector('$bili_row')).color === 'rgb(0, 174, 236)'
    && getComputedStyle(document.querySelector('$bili_row')).backgroundColor === 'rgba(0, 0, 0, 0)'
    && document.getElementById('himind-tooltip').textContent === '保存到 himind'"

# 三、单个视频点保存
act click "$bili_row"
bili_state saved
toast_has "已保存「虚构的观星人」的视频"
saved_on_backend "$bili_one" "$bili_samples" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
sample = json.load(open(sys.argv[3]))["single"]
assert saved["source"] == "bili" and saved["action"] == "save" and saved["root"]["id"] == sys.argv[2], ("防：编号对不上", saved["root"])
assert saved["raw"] == sample["raw"], ("防：交上去的和后台样例不一样", saved["raw"])
if "kind" in saved["root"]:  # 假后台记着整个请求；真后台只留在内存里，资料库里没有（BiliVideoFileTests 守着）
    at = lambda id: [f"https://upos-sz-fake.bilivideo.com/upgcxcode/1001/1001_nb2-1-{id}.m4s?mid=7"]
    want = {"page": 1, "cid": 1001, "accept": [80, 64], "video": [{"id": 80, "codecs": "avc1.640028", "urls": at(30080)}],
            "audio": [{"id": 30280, "codecs": "mp4a.40.2", "urls": at(30280)}]}
    assert saved.get("play") == want, ("防：没带上这一集的播放地址，himind 只能用下载工具下", saved.get("play"))
    print("✓ 哔哩哔哩：这一集的播放地址单独一格交上去，没混进原始数据")
PY
print -r -- "✓ 哔哩哔哩：点保存变蓝勾，提示带 UP 主名字；${backend_name}收到的和样例一样（页面上多出来的字段没带）"
ab eval "document.activeElement?.blur(); true" >/dev/null
act hover "h1"
bili_settled
check "哔哩哔哩：存好了，鼠标移开整项也是蓝的（和那一排点过赞的一个样子），圆里是勾" \
  "getComputedStyle(document.querySelector('$bili_row')).color === 'rgb(0, 174, 236)' && document.querySelector('$bili_row circle').style.fill !== ''"
check "哔哩哔哩：存的时候没向外面要任何东西（防：页面上有的东西还去问哔哩哔哩）" \
  "fetch('/asked').then((reply) => reply.json())
    .then((asked) => (asked.length === 0 && window.__blocked.length === 0) || JSON.stringify([asked, window.__blocked]))"
check "哔哩哔哩：真没有字幕的，提示条不提字幕（防：每首歌都说一句没取到字幕）" "!globalThis.himindSeen.said.join().includes('字幕')"

# 四、换视频（不重新载入）：按钮跟着换；页面上那一份慢一拍，点得快也存眼前这一条；第 2 集记下在看第几集
ab eval "window.biliGo('$bili_parts', 2)" >/dev/null
bili_on "$bili_parts"
check "哔哩哔哩：换了视频，按钮跟着换到新的那一条、还没存，只放一个" \
  "document.querySelectorAll('.himind-save-button').length === 1 && document.querySelector('$bili_row').dataset.state === 'default'"
act click "$bili_row"
bili_state saved
saved_on_backend "$bili_parts" "$bili_samples" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
sample = json.load(open(sys.argv[3]))["parts"]
assert saved, "防：换视频以后点保存，没存上眼前这一条"
assert saved["raw"] == sample["raw"], ("防：存成上一个视频、第几集记错，字幕没带上或者带了机器翻的", saved["raw"])
if "kind" in saved["root"]:  # 假后台记着整个请求；真后台只留在内存里，资料库里没有（BiliVideoFileTests 守着）
    at = lambda id: [f"https://upos-sz-fake.bilivideo.com/upgcxcode/2002/2002_nb2-1-{id}.m4s?mid=7"]
    want = {"page": 2, "cid": 2002, "accept": [80, 64], "video": [{"id": 80, "codecs": "avc1.640028", "urls": at(30080)}],
            "audio": [{"id": 30280, "codecs": "mp4a.40.2", "urls": at(30280)}]}
    assert saved.get("play") == want, ("防：带的是上一个视频的播放地址，下成别的视频", saved.get("play"))
    print("✓ 哔哩哔哩：换视频以后，带的是眼前这一集（第 2 集）的播放地址")
PY
print -r -- "✓ 哔哩哔哩：换视频后马上点保存，存下的是眼前这个多集视频（3 集、记着正在看第 2 集），带着这一集的字幕"
check "哔哩哔哩：字幕只要了一份，是听出来的原文（防：把机器翻的英文也要一遍）" \
  "fetch('/subtitles').then((reply) => reply.json()).then((got) => got.join() === '/subtitle/2002' || JSON.stringify(got))"
# 滚到评论区、点开一条的回复，再存一次：带上已经显示出来的（第 09 张）。后面换到合集那一条，存下的整份比过，不会带着这些
ab eval "window.biliScroll().then(() => window.biliUnfold('7002'))" >/dev/null
act click "$bili_row"
toast_has "已重新抓取这个视频"
saved_on_backend "$bili_parts" "$bili_samples" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
samples = json.load(open(sys.argv[3]))
want = {**samples["parts"]["raw"], "comments": samples["comments"]}
assert saved["raw"] == want, ("防：显示出来的评论没带上、回复没挂在那一条下面，或者多带了看的人点没点过赞", saved["raw"].get("comments"))
PY
print -r -- "✓ 哔哩哔哩：滚到评论区、点开回复以后再存，带上显示出来的评论：置顶的在前，图和回复都在"

# 五、合集里的一条
ab eval "window.biliGo('$bili_season')" >/dev/null
bili_on "$bili_season"
act click "$bili_row"
bili_state saved
saved_on_backend "$bili_season" "$bili_samples" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
sample = json.load(open(sys.argv[3]))["season"]
assert saved and saved["raw"] == sample["raw"], ("防：合集里的一条存错、合集名没带", saved and saved["raw"])
PY
print -r -- "✓ 哔哩哔哩：合集里的一条存下的是这一条，带着合集名"
toast_has "已保存「虚构的铁道迷」的视频，登录哔哩哔哩后重新抓取可带上字幕"
print -r -- "✓ 哔哩哔哩：网页没登录、拿不到字幕的照样存，提示条说登录后可以带上"

# 六、存过的打开就是蓝勾；老的 av 号链接认成同一条
bili_open "/video/av100000001"
bili_on "$bili_one"
bili_state saved
print -r -- "✓ 哔哩哔哩：老的 av 号链接认成同一条，存过的打开就是蓝勾"

# 七、窗口窄：那一排放不下带字的一格，只留图标，右边那一组不换行；宽回来字也回来
ab eval "window.biliWidth(668)" >/dev/null
ab wait --fn "document.querySelector('$bili_row').hasAttribute('data-bare')" >/dev/null
check "哔哩哔哩：窄窗口只留图标（28），和分享隔 8，右边那一组没被挤换行（防：「稿件举报」被挤成两行）" \
  "(() => { const b = document.querySelector('$bili_row'), share = b.previousElementSibling.getBoundingClientRect(), r = b.getBoundingClientRect();
    const right = document.querySelector('.video-toolbar-right');
    const got = { width: r.width, gap: r.left - share.right, caption: getComputedStyle(b.querySelector('.himind-save-caption')).display,
      right: [right.getBoundingClientRect().width, right.getBoundingClientRect().height] };
    return (got.width === 28 && Math.abs(got.gap - 8) < 0.5 && got.caption === 'none'
      && got.right[0] === 214 && got.right[1] === 28) || JSON.stringify(got); })()"
ab eval "window.biliWidth(978)" >/dev/null
ab wait --fn "!document.querySelector('$bili_row').hasAttribute('data-bare')" >/dev/null
bili_settled
check "哔哩哔哩：窗口宽回来，字也回来（这一条存过，整项是蓝的）" "$(bili_aligned 'rgb(0, 174, 236)')"

# 八、自动保存（第 10 张）：himind 设置里「哔哩哔哩」开着，打开一条就存，换到下一条（自动连播也是这样换的）也存；封面上路过的不存；关着只有按钮
bili_quiet="!document.getElementById('himind-toast')"  # 这一页一条提示都没出过
bili_auto=BV1Auto00001
bili_auto_next=BV1Auto00002
bili_open "/video/$bili_auto"
bili_on "$bili_auto"
sleep 1  # 给插件问开关的时间：这里要的是不存
check "哔哩哔哩自动保存：关着（默认），打开视频不存、不出提示，只有按钮（防：一装上插件，看过的视频全存进来）" \
  "document.querySelector('$bili_row').dataset.state === 'default' && $bili_quiet"
auto_save_switch bili true
ab open "http://127.0.0.1:$bili_port/" >/dev/null
ab wait --fn "document.querySelectorAll('.himind-save-button').length > 0" >/dev/null
sleep 1
check "哔哩哔哩自动保存：开着，首页封面上路过的不存、不出提示（防：刷一下首页存进来几十条）" "$bili_quiet"
bili_open "/video/$bili_auto"
bili_state saved
toast_has "已保存「虚构的观星人」的视频"
saved_on_backend "$bili_auto" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["action"] == "save" and saved["raw"]["videoData"]["bvid"] == sys.argv[2], ("防：自动存的没到后台、或当成重新抓取", saved and saved["action"])
PY
print -r -- "✓ 哔哩哔哩自动保存：开着，打开视频页不用点就存进${backend_name}"
ab eval "window.biliGo('$bili_auto_next')" >/dev/null
bili_on "$bili_auto_next"
bili_state saved
saved_on_backend "$bili_auto_next" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["action"] == "save" and saved["raw"]["videoData"]["bvid"] == sys.argv[2], "防：换到下一条，没自动存、或者存成上一条"
if "kind" in saved["root"]:  # 假后台记着整个请求
    assert saved.get("play"), "防：自动保存来得快，播放地址还没到就交了，himind 只能用下载工具下"
PY
print -r -- "✓ 哔哩哔哩自动保存：换到下一条，那一条也存，播放地址晚到一会儿也带上了"
bili_open "/video/$bili_auto"
bili_state saved
sleep 1
check "哔哩哔哩自动保存：同一个标签页里又打开这一条，不再存、不出提示（防：每打开一次存一遍）" "$bili_quiet"
auto_save_switch bili false

kill "$bili_pid" 2>/dev/null || true
wait "$bili_pid" 2>/dev/null || true
bili_pid=""
