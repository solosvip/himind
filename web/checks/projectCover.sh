# 网页检查：给 GitHub 项目换封面（browserCheck.sh 拼进来跑，GitHub这条线第 09 张；用 browserCheck.sh 的 open_shell、$S）。
# 1 指着封面才出按钮、打开的几张、点一张换上、来回换、换不成；2 没有封面的（星图）自己选一张、取消、不能用的图。
# 假后台把换过的记在内存里（fakeProjectCovers.ts）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
cover_posts="window.__fakeShell.sent.filter((one) => one.method === 'POST' && one.path?.startsWith('/v1/github/covers'))"
C=window.__cv
open_covers() {
  open_shell "?sources=all&projects=48"
  ab eval "$(cat "$here/projectCoverHelpers.js")" >/dev/null
  ab eval "$C.go()" >/dev/null
  expect "墙在（检查自己的准备）" "$S.\$\$('.list-pane .note-card').length > 4"
  ab eval "$C.open('$1')" >/dev/null
  expect "点开 $1（检查自己的准备）" "$S.detail() === 'split' && !$S.animating() && !!$C.act() && $C.still()"
}

if section 1 来回换; then
open_covers tidepool
ab mouse move 700 20 >/dev/null
expect "平时封面上什么都不压（防：一颗按钮一直挡着封面）" "getComputedStyle($C.act()).opacity === '0'"
ab hover ".project-detail-cover" >/dev/null
expect "指着封面：右下角出「更换封面」「重做封面」，离右边、下边一样远" \
  "getComputedStyle($C.act()).opacity === '1' && $C.act().textContent === '更换封面' && $C.act('redraw').textContent === '重做封面'
    && $C.corner().every((one) => one === $S.px('--sp-12'))"
ab eval "$C.act().click()" >/dev/null
expect "点开：默认的、从 HiGitHub 搬来的、自己选过的写着哪天，最后一格是选图片；默认那张圈着" \
  "/^默认封面\\|HiGitHub 封面\\|自选 · (2026年)?11月18日\\|选择图片\$/.test($C.says()) && $C.worn() === 0 || $C.says()"
# 面板长出来要一会儿，等它停稳了再量（当场量，机器慢时量到的是半路上的）
expect "默认那格画的就是墙上那张；几格都是 2:1、一样大，面板整个在窗口里" "$C.both(0) && $C.even() && $C.inside()"
ab eval "$pace.hold('covers'); $C.cells()[1].click()" >/dev/null
expect "点一张：马上圈到它上面（防：点了没反应）" \
  "$C.worn() === 1 && $cover_posts.at(-1).path === '/v1/github/covers/use' && JSON.parse($cover_posts.at(-1).body).name === 'HiGitHub'"
ab eval "$C.watch(); $pace.release('covers')" >/dev/null
expect "换上了：点开的这张、墙上那张一起换，面板还开着能接着比" "$C.both(1) && $C.still() && $C.worn() === 1 || $C.says()"
check "换的时候新的盖着旧的淡进来，一帧都没露出灰底（防：闪一下空白）" \
  "window.__bare === 0 && window.__faint > 0 || JSON.stringify([window.__bare, window.__faint])"
ab eval "$C.unwatch(); $C.cells()[1].click()" >/dev/null
check "点正用着的那张：不再问后台" "$cover_posts.length === 1"
ab eval "$C.cells()[2].click(); $C.cells()[0].click()" >/dev/null
expect "接连点两张：换成后点的那张，默认的还是原来的样子" "$cover_posts.length === 3 && $C.worn() === 0 && $C.both(0) && $C.still()"
ab eval "window.__fakeShell.covers.problem = '默认封面无法下载：无法连接网站'; $C.cells()[2].click()" >/dev/null
expect "没换成：圈回原来那张，提示条写后台的原话，封面不动（防：圈着一张，画着另一张）" \
  "$C.toast() === '默认封面无法下载：无法连接网站' && $C.worn() === 0 && $C.both(0)"
ab press Escape >/dev/null
expect "Esc 只关面板，项目还开着" "$C.cells().length === 0 && $S.detail() === 'split'"
no_page_errors "换封面：来回换"
fi

if section 2 自己选; then
open_covers hanzi-kit
ab eval "$C.act().click()" >/dev/null
expect "没有封面的：默认那格画着同一张星图，只有它和「选择图片」" "$C.says() === '默认封面|选择图片' && $C.both(0) && $C.worn() === 0"
ab eval "window.__fakeShell.covers.pick = null; $C.cells()[1].click()" >/dev/null
expect "点「选择图片」：叫外框弹选图片的面板；点了取消什么都不变" \
  "window.__fakeShell.sent.filter((one) => one.what === 'cover-image').length === 1 && $C.cells().length === 0 && $C.act().textContent === '更换封面'"
check "取消了没有去换" "$cover_posts.length === 0"
menus_gone
ab eval "window.__fakeShell.covers.pick = '/Users/me/Pictures/lamp.png'; $pace.hold('covers'); $C.act().click()" >/dev/null
expect "再打开（检查自己的准备）" "$C.cells().length === 2"
ab eval "$C.cells()[1].click()" >/dev/null
expect "选好了：按钮写着正在更换、不用指着也看得到（防：不知道在不在动）" \
  "$C.act().textContent === '正在更换' && getComputedStyle($C.act()).opacity === '1' && $cover_posts.at(-1)?.path === '/v1/github/covers/add'"
ab eval "$C.act().click()" >/dev/null
check "正在换时点不开面板" "$C.cells().length === 0"
ab eval "$C.watch(); $pace.release('covers')" >/dev/null
expect "换好了：两处都从星图换成选的那张，按钮变回「更换封面」" "$C.act().textContent === '更换封面' && $C.still() && $C.charts() === 0"
check "从星图换过去也没露出灰底" "window.__bare === 0 || window.__bare"
ab eval "$C.unwatch(); $C.act().click()" >/dev/null
expect "再打开：多了一格自选、圈着它，默认那格还是星图" \
  "$C.cells().length === 3 && $C.worn() === 1 && $C.both(1) && !!$C.cells()[0].querySelector('[data-star-chart]')"
ab eval "$C.cells()[0].click()" >/dev/null
expect "换回默认：又是星图" "$C.worn() === 0 && $C.charts() === 2"
ab eval "window.__fakeShell.covers.problem = '所选文件不是可用的图片，或图片尺寸过大'; $C.cells()[2].click()" >/dev/null
expect "选了不能用的图：写明原因，封面不动" \
  "$C.toast() === '所选文件不是可用的图片，或图片尺寸过大' && $C.act().textContent === '更换封面' && $C.charts() === 2"
no_page_errors "换封面：自己选"
fi
