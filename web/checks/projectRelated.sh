# 网页检查：相近的项目（browserCheck.sh 拼进来跑，GitHub这条线第 10 张；用 browserCheck.sh 的 open_shell、$S）。
# 1 列出来的几个、点过去详情换成它、「‹」和 ⌘[ ⌘] 一层层走、没有相近的不留空、列着的变了跟着变；
# 2 相近的回来以前说明书先等着、一直不回来照样画、点到这张列表里没有的那一个、铺满着点、两种宽度的排法。
# 哪几个相近写在假外框的 fakeProjects.ts（NEAR）；真的照向量比在后台检查里（RelatedProjectsTests.swift）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
N=window.__nr
open_related() {
  open_shell "?sources=all&projects=48"
  ab eval "$(cat "$here/projectRelatedHelpers.js")" >/dev/null
  ab eval "$N.enter()" >/dev/null
  expect "墙在（检查自己的准备）" "!!$N.card('sitebloom') && !!$N.card('tidepool')"
}

if section 1 点过去退回来; then
open_related
ab eval "$S.bring('sitebloom').then((one) => one.click())" >/dev/null
expect "点开一个：列着相近的四个，最像的在前" \
  "$S.detail() === 'split' && !$S.animating() && $N.says() === 'mica-ui|shader-garden|mosaic-grid|paperfold' || $N.says()"
check "这一块在话题下面、说明书上面" "$N.between()"
ab eval "$S.bring('mica-ui').then(() => true)" >/dev/null
check "一个是小封面、名字和一句话；封面和墙上是同一张" "(() => { const one = $N.ones()[0]; \
  return one.querySelector('.project-line').textContent === '一套安静好看的网页组件，复制进项目就能用' \
    && one.querySelector('img').src === $N.card('mica-ui').querySelector('.card-img img').src; })()"
check "分两栏时排成一列，左边和名字对齐，字不伸出去" "$N.columns() === 1 && $N.tidy()"
check "一开始工具栏上没有「‹」" "!$N.back()"
ab eval "$N.go('shader-garden')" >/dev/null
expect "点一个：详情换成它，「‹」写着退回哪个，墙上圈到它、滚到露着（防：点了不知道去了哪、回不来）" \
  "$N.at('shader-garden / 返回 sitebloom / shader-garden') && $N.seen() || $N.where()"
check "还是那张墙，一个没少" "$S.\$('.home-find-count').innerText.includes('48')"
ab eval "$N.go('paperfold')" >/dev/null
expect "再点一个：又是一层" "$N.at('paperfold / 返回 shader-garden / paperfold') || $N.where()"
ab eval "$S.navKey('back')" >/dev/null
expect "⌘[ 退一层" "$N.at('shader-garden / 返回 sitebloom / shader-garden') || $N.where()"
ab eval "$N.back().click()" >/dev/null
expect "点「‹」再退一层：回到最先那个，「‹」没了" "$N.at('sitebloom /  / sitebloom') && $N.seen() || $N.where()"
ab eval "$S.navKey('forward')" >/dev/null
expect "⌘] 又到点过去的那个" "$N.at('shader-garden / 返回 sitebloom / shader-garden') || $N.where()"
ab eval "$S.hit('ArrowDown')" >/dev/null
expect "这时按 ↓：照墙上的位置接着走，「‹」收起来（防：看着别的，按钮还写着退回哪个）" "$N.name() !== 'shader-garden' && !$N.back() && !$S.animating() || $N.where()"

# 列着的变了
ab eval "$S.bring('nightshift').then((one) => one.click())" >/dev/null
expect "换一个：列的是它自己的（防：还摆着上一个的）" "$N.name() === 'nightshift' && $N.says() === 'agent-loom|skill-press' || $N.says()"
ab eval "(() => { const F = $N.F, gone = F.items.find((one) => one.lead === 'agent-loom'); \
  F.items = F.items.map((one) => (one === gone ? { ...one, trashed: true } : one)); F.mark([gone.id], { read: true }); })()" >/dev/null
expect "列着的一个进了废纸篓：这里也没了（防：点过去是废纸篓里的）" "$N.says() === 'skill-press' || $N.says()"
ab eval "$S.bring('hanzi-kit').then((one) => one.click())" >/dev/null
expect "没有相近的：说明书照样在，这一块不出现，不留空框" "$N.name() === 'hanzi-kit' && !!$N.d('.project-readme .md-body') && !$N.d('.project-near')"
no_page_errors "相近的项目：点过去退回来"
fi

if section 2 等和排法; then
open_related
ab eval "$N.watch(); $S.bring('sitebloom').then((one) => one.click())" >/dev/null
expect "点开（检查自己的准备）" "$N.ones().length === 4 && !!$N.d('.project-readme .md-body')"
check "说明书没有先画出来、再被它往下推" "window.__early === 0 || String(window.__early)"
ab eval "window.__fakeShell.pace.hold('related'); $S.bring('tidepool').then((one) => one.click())" >/dev/null
expect "相近的一直没回来：说明书照样画出来（防：等着它，说明书一直空着）" "$N.name() === 'tidepool' && !!$N.d('.project-readme .md-body') && !$N.d('.project-near')"
ab eval "window.__fakeShell.pace.release('related')" >/dev/null
expect "回来了就列上" "$N.says() === 'lens-ocr'"

# 铺满着点
ab eval "$S.fullKey()" >/dev/null
expect "铺满（检查自己的准备）" "$S.detail() === 'full' && !$S.animating()"
ab eval "$N.watchFull(); $N.go('lens-ocr')" >/dev/null
expect "铺满着点一个：换成它" "$N.name() === 'lens-ocr' && $N.back()?.getAttribute('aria-label') === '返回 tidepool' && !$S.animating() || $N.where()"
check "一帧都没退出铺满（防：闪一下两栏）" "window.__left === 0 && window.__frames > 3 || JSON.stringify([window.__left, window.__frames])"
ab eval "$N.back().click()" >/dev/null
expect "退回来还是铺满的" "$N.name() === 'tidepool' && $S.detail() === 'full' && !$N.back() && window.__left === 0"

# 这张列表里没有的那一个：到「自动化与效率」那一类，点的 cloudnest 在「运维与部署」
ab eval "$S.fullKey()" >/dev/null
expect "从铺满退回来，墙上圈着的还是它（检查自己的准备）" "$S.detail() === 'split' && $N.at('tidepool /  / tidepool')"
ab eval "[...$S.\$\$('.sb .nav-row')].find((one) => one.textContent.startsWith('自动化与效率')).click()" >/dev/null
expect "到一个分类（检查自己的准备）" "!!$N.card('bookmark-attic') && !$N.card('cloudnest') && !$S.animating()"
ab eval "$S.bring('bookmark-attic').then((one) => one.click())" >/dev/null
expect "点开（检查自己的准备）" "$N.name() === 'bookmark-attic' && $N.says() === 'otter-sync|cloudnest|atlas-tiles' && !$S.animating() || $N.says()"
ab eval "window.__cards = $S.\$\$('.list-pane .note-card').length; $N.go('cloudnest')" >/dev/null
expect "点别的分类里的那个：详情换成它，墙一张没变（防：关掉了详情，或者跳到别的列表去）" \
  "$N.at('cloudnest / 返回 bookmark-attic / ') && $S.\$\$('.list-pane .note-card').length === window.__cards || $N.where()"
ab eval "$N.back().click()" >/dev/null
expect "退得回来" "$N.at('bookmark-attic /  / bookmark-attic') || $N.where()"
ab eval "$N.go('cloudnest')" >/dev/null
expect "再点过去（检查自己的准备）" "$N.at('cloudnest / 返回 bookmark-attic / ')"
ab eval "$S.hit('ArrowDown')" >/dev/null
expect "这时按 ↓：从墙上最后看的那张接着走（防：按了没反应）" "$N.at('bookmark-attic-2 /  / bookmark-attic-2') || $N.where()"

# 排法
ab eval "$N.enter()" >/dev/null
expect "回到全部（检查自己的准备）" "!!$N.card('sitebloom') && !$S.animating()"
ab eval "$S.bring('sitebloom').then((one) => one.click())" >/dev/null
expect "点开（检查自己的准备）" "$N.name() === 'sitebloom' && $N.ones().length === 4 && !$S.animating()"
ab eval "$S.fullKey()" >/dev/null
expect "铺满时两个并排，左边和名字对齐" "$S.detail() === 'full' && !$S.animating() && $N.columns() === 2 && $N.tidy()"
ab set viewport 520 700 >/dev/null
expect "最窄时排成一列，字不伸出去" "innerWidth === 520 && !$S.animating() && $N.columns() === 1 && $N.tidy() || $N.columns()"
ab eval "$N.go('mica-ui')" >/dev/null
expect "最窄时工具栏放得下「‹」：几颗按钮谁也不压谁" "$N.name() === 'mica-ui' && !$S.animating() && (() => { \
  const all = $N.dd('.tb .capsule').map((one) => one.getBoundingClientRect()).sort((a, b) => a.left - b.left); \
  return all.length === 3 && all.every((one, n) => n === 0 || one.left >= all[n - 1].right) || all.length; })()"
ab set viewport 1440 900 >/dev/null
no_page_errors "相近的项目：等和排法"
fi
