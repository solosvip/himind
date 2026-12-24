# 网页检查：知识库几页在每种纸上，纸拉满和调到最透，要读的字都过 4.5:1，叶子、线和标记也认得出来（browserCheck.sh 拼进来跑，自己开页）。
# 正式版里藏着，?sources=all 才露出来。有哪几种纸、最透到多少从设置「外观」里读；底下垫的是真窗口里量的底板玻璃，
# 窗口后面是白的、是黑的两头都算（量法和 appearance.sh 一样）；字压着淡绿底、灰块的，那一层也算进去。
# 最后一段是图上的：全白的图、很花的图（假外框画的）底下那根白线，照真拍下来的点算。
# HIMIND_KN_SHOTS 指到哪，就在最难的那种纸上（米灰、最透、窗口后面是黑的）每页拍一张放哪。每个 ✓ 后面写着它防什么问题。
K=window.__paper

# 打开窗口，把每种纸读出来，再走进知识库
to_kb() {
  ab set viewport 1440 900 >/dev/null
  open_shell "?sources=all"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
  ab eval "$(cat $here/settingsHelpers.js); $(cat $here/appearanceHelpers.js); $(cat $here/knowledgePaperHelpers.js)" >/dev/null
  T=window.__set
  enter_settings 外观
  expect "打开设置「外观」" "window.__look.names().length > 1"
  check "读出每种纸拉满和最透的样子（防：一种纸都没量也算过）" "$K.readPapers().then((many) => many === window.__look.names().length * 2)"
  ab eval "$T.\$('.sb [data-leave]').click()" >/dev/null
  to_page '.sb-nav [data-kb]' .kt-trunk
}
# 点 $1，等 $2 出来、走动的过渡放完、页面停稳
to_page() {
  ab wait --fn "!!document.querySelector('$1')" >/dev/null 2>&1 || true
  ab eval "document.querySelector('$1').click()" >/dev/null
  ab wait --fn "!!document.querySelector('$2') && !document.querySelector('.kb-walk')" >/dev/null 2>&1 || true
  steady "document.getElementsByTagName('*').length"
}
# 现在开着的这一页叫 $1：每种纸上量一遍
clear_on_paper() {
  check "$1：要读的字在每种纸上都过 4.5:1，叶子和线认得出（防：换一种纸、调透以后，绿字和小字糊进纸里）" "$K.everyPaper('.list-pane')"
  [[ -z ${HIMIND_KN_SHOTS-} ]] || ab screenshot "$HIMIND_KN_SHOTS/纸上-$1.png" >/dev/null 2>&1
}
[[ -z ${HIMIND_KN_SHOTS-} ]] || mkdir -p $HIMIND_KN_SHOTS

if section 1 树和主题; then
to_kb
clear_on_paper 知识树
to_page .kt-trunk '.kt-limb .kt-row'
clear_on_paper 分支页
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-proof
clear_on_paper 主题页
# 窗口窄了，依据挪到句子下面、垫着一块灰
ab set viewport 640 900 >/dev/null
expect "窗口窄了：依据放在点中那一句下面" "document.querySelector('.tp')?.dataset.columns === '1' && !!document.querySelector('.tp-proof')"
clear_on_paper 主题页-窄窗口
ab set viewport 1440 900 >/dev/null
to_page '[data-kb-row=waiting]' .kb-wts
clear_on_paper 待归类
to_page '[data-kb-row=recent]' .kb-feed
clear_on_paper 最近更新
check "每一页都真量到了字（防：选错地方，一个字没量也算过）" "$K.count() > 1500"
no_page_errors "知识库：树和主题在每种纸上"
fi

if section 2 列表和条目; then
to_kb
to_page '[data-kb-row=d0000000001]' .kb-wv
clear_on_paper 知识点
to_page '[data-kb-row=d0000000002]' .kb-card
clear_on_paper 提示词
to_page .kb-open '.kb-en h1'
clear_on_paper 条目页-提示词
to_page '[data-kb-row=d0000000003]' .kb-op
clear_on_paper 写作方法
to_page '[data-kb-row=d0000000004]' .kb-pi
clear_on_paper 选题
to_page '[data-kb-row=d0000000005]' .kb-tool
clear_on_paper 工具
to_page .kb-tool-open '.kb-en h1'
clear_on_paper 条目页-工具
check "每一页都真量到了字（防：选错地方，一个字没量也算过）" "$K.count() > 1500"
no_page_errors "知识库：列表和条目在每种纸上"
fi

if section 3 图上的白线; then
to_kb
to_page '[data-kb-row=d0000000002]' .kb-card
ab wait --fn "[...document.querySelectorAll('.kb-see img')].every((img) => img.complete && getComputedStyle(img).opacity === '1')" >/dev/null 2>&1 || true
ab screenshot "$work/图上的白线.png" >/dev/null
[[ -z ${HIMIND_KN_SHOTS-} ]] || cp "$work/图上的白线.png" "$HIMIND_KN_SHOTS/图上的白线.png"
{ print -rn -- "window.__shot = 'data:image/png;base64,"; base64 <"$work/图上的白线.png" | tr -d '\n'; print -r -- "'; true"; } | ab eval --stdin >/dev/null
check "视频提示词那根白线和刻度：压在全白的图、很花的图上，和旁边都差到 3:1 以上（防：图一亮线就没了，看不出片子多长、哪儿换镜头）" \
  "$K.filmLines(window.__shot).then((lows) => (lows.全白 >= 3 && lows.很花 >= 3 && Object.values(lows).every((one) => one >= 3)) || JSON.stringify(lows))"
ab hover '.kb-card' >/dev/null
expect "停上去露出「复制」：字垫着不透的白底（防：图花的时候字糊在图里）" "(() => { const el = document.querySelector('.kb-card .kb-copy'), look = window.__look, s = getComputedStyle(el);
  const under = look.rgba(s.backgroundColor); return s.opacity === '1' && under[3] === 1 && look.ratio(look.rgba(s.color), under) >= 4.5; })()"
ab hover '.kb-card .kb-copy' >/dev/null
expect "指针移到「复制」上：底下还是不透的（防：停上去换成半透明的淡绿，图从字底下透出来）" "(() => { const el = document.querySelector('.kb-card .kb-copy');
  return el.matches(':hover') && window.__look.rgba(getComputedStyle(el).backgroundColor)[3] === 1; })()"
[[ -z ${HIMIND_KN_SHOTS-} ]] || ab screenshot "$HIMIND_KN_SHOTS/图上的复制.png" >/dev/null 2>&1
no_page_errors "知识库：图上的白线"
fi
