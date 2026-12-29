# 网页检查：「提示词」里视频、前端那两类，和一套的（browserCheck.sh 拼进来跑，提示词第 03、14～16 张；用 browserCheck.sh 的 open_shell、$S）。
# 1 墙：格子一样大，指着就放、写着这几秒在演什么，指细线跳到那几秒，点名字复制；2 展开：接着放、字跟着亮、跳、拖、换一条、出声；
# 3 放不了的：几段视频换着看、没有视频的、视频打不开的；4 搜、各种宽、正在来的、空着的；5 前端；6 一套：先画图再做片子的。
# 编的十四条（filmSamples.ts，?films=14）、前端四条（?webs=4）、一套（?steps=1），能放的那段是 pages/film.webm。每个 ✓ 后面写着它防什么问题。
P=window.__pp
G=window.__fakeShell.prompts
# $1 网址后面带什么；$2 进去以后先做的一句，不写是换上能放的视频；$3 看哪一类，不写是视频
films_page() {
  open_shell "$1"
  ab eval "Object.assign(window.__fakeShell.ai.uses, { promptGather: 'm00000001', quickDecide: 'm00000001' }); \
    $(cat $here/promptWallHelpers.js $here/promptFilmsHelpers.js)" >/dev/null
  expect "侧栏「提示词」点进去（检查自己的准备）" "$S.detail() === 'none' && !!$P.words() || ($P.go(), false)"
  ab eval "${2-$P.playable()}" >/dev/null
  ab eval "$P.kind('${3-video}')" >/dev/null
  expect "到了这一类（检查自己的准备）" "$P.still() && !!$S.\$('.prompt-wall .prompt-film, .prompt-blank')"
}
# 鼠标放过去，再动一下：头一下可能撞上页面还在动，不算指着
point() {
  local at=$(ab eval "$1")
  at=${at//\"/}
  ab mouse move ${=at} >/dev/null
  ab mouse move $(( ${at% *} + 3 )) ${at#* } >/dev/null
}
click_here() { ab mouse down >/dev/null; ab mouse up >/dev/null; }
# 只留搜得到的那一条，点开它
only() {
  ab eval "$P.seek('$1')" >/dev/null
  expect "只剩「$1」这一条（检查自己的准备）" "$P.still() && $P.cells().length === 1 && !!$P.film($2)"
  ab eval "$P.openFilm($2)" >/dev/null
}

if section 1 墙; then
ab set viewport 2082 1229 >/dev/null
films_page "?prompts=0&films=14"
expect "一条一格，格子一样大，左右顶到边、缝处处一样（防：几秒的一小条、一分钟的一长条，参差不齐）" "$P.still() && $P.cells().length === 14 && $P.tidy()"
expect "名字底下写模型、几秒；没有视频的、没下载的、没有画面的写明（防：点开了才知道放不了）" \
  "JSON.stringify([0, 5, 6, 10].map($P.facts)) === JSON.stringify(['Seedance 2.5 · 30 秒', 'Seedance 2.5 · 15 秒 · 没有视频', '10 秒 · 视频未下载', \
    'Seedance 2.5 · 10 秒']) && $P.facts(12).endsWith('没有画面') || JSON.stringify([0, 5, 6, 10, 12].map($P.facts))"
expect "画面占满：横的一张，竖的并排三个时刻，方的两个（防：竖的裁掉一大半，或者两边空着）" \
  "[0, 2, 13].map($P.panes).join() === '1,3,2' || [0, 2, 13].map($P.panes).join()"
expect "连封面都没有的：格子里写每段在演什么（防：一块空白）" \
  "$P.film(12).querySelector('.prompt-shot-words').textContent === $P.of($P.film(12)).segments.map((one) => one.line).join('\\n')"
expect "细线照分段断开，长短就是秒数；没分段的是一整条" "[0, 1, 3].map((n) => $P.parts(n).length).join() === '6,1,12' && $P.evenSeconds(0)"

point "$P.spotOf(0)"
expect "指着一格停一小会儿：从头放起来，不出声，别的不动；底下写着这几秒在演什么，细线跟着走" \
  "$P.live(0)?.at > 0.2 && !$P.live(0).paused && $P.live(0).quiet && $P.playing() === 1 && $P.follows(0) === true \
    || JSON.stringify([$P.live(0), $P.playing(), $P.follows(0)])"
point "$P.ruleSpot(0, 17)"
expect "指着细线的第十七秒：跳到那儿接着放（防：要等它自己放到）" \
  "$P.live(0)?.at > 16.8 && $P.live(0).at < 28 && $P.follows(0) === true || JSON.stringify([$P.live(0), $P.follows(0)])"
ab mouse move 1300 8 >/dev/null
expect "移开：停下来，那一行换回模型和几秒（防：放着的一直放，几个一起动）" "$P.playing() === 0 && $P.facts(0) === 'Seedance 2.5 · 30 秒' || $P.facts(0)"
point "$P.spotOf(5)"
expect "平台没给视频的：左右划着，一段段看在演什么" "$P.playing() === 0 && $P.facts(5) === $P.saysAt(5, 7.5) || $P.facts(5)"
point "$P.spotOf(5, 0.9)"
expect "划到右边：是最后那几秒" "$P.facts(5) === $P.saysAt(5, 14) || $P.facts(5)"
point "$P.spotOf(1)"
expect "没分段的：照样放，底下还写着它几秒" "$P.live(1)?.at > 0.2 && $P.facts(1) === '15 秒' || JSON.stringify([$P.live(1), $P.facts(1)])"

point "$P.footOf(0)"
click_here
expect "点名字：复制的是全文，一个字不差；那儿写着已复制，不展开" \
  "$P.copied() === $P.of($P.film(0)).text && $P.film(0).querySelector('.prompt-copied').textContent.includes('已复制') && !$P.panel() \
    || String($P.copied()).slice(0, 80)"
no_page_errors "视频提示词：墙"
fi

if section 2 展开; then
ab set viewport 1440 900 >/dev/null
films_page "?prompts=0&films=14"
point "$P.ruleSpot(0, 12)"
expect "指到第十二秒（检查自己的准备）" "$P.live(0)?.at > 11.8 || JSON.stringify($P.live(0))"
point "$P.spotOf(0)"
click_here
expect "点画面：在它那一排下面分开一块，从正放到的那一秒接着放（防：每回都从头看）" \
  "$P.still() && $P.parted(28) === true && $P.title() === '纸船过港' && !$P.now().paused && $P.now().currentTime > 12 && $P.now().muted \
    || JSON.stringify([$P.parted(28), $P.now()?.currentTime, $P.now()?.paused])"
ab press Space >/dev/null
expect "空格：停在那儿，页面不往下滚" "$P.now().paused && $P.still()"
ab eval "$P.inside('.prompt-track').focus()" >/dev/null
ab press Home >/dev/null
expect "底下那条就是进度条：回到头，头一段的画面和字亮着，别的退成灰的" "$P.now().currentTime === 0 && $P.together()"
ab press End >/dev/null
expect "到末尾：最后一段亮着，字自己滚到那儿（防：放到后半段，亮的字在看不见的地方）" "$P.now().currentTime > 29 && $P.together() && $P.litShown()"
ab eval "$P.inside('[data-beat=\"1\"] .prompt-clock').click()" >/dev/null
expect "点字里第二段的时间：画面跳到那一秒，接着放" \
  "!$P.now().paused && $P.now().currentTime > 4 && $P.now().currentTime < 14 && $P.inside('[data-beat=\"1\"] .prompt-clock').textContent === '4–9s' \
    || JSON.stringify([$P.now().paused, $P.now().currentTime])"
ab eval "$P.act('暂停').click()" >/dev/null
expect "停（检查自己的准备）" "$P.now().paused"
from=$(ab eval "$P.trackSpot(6)") to=$(ab eval "$P.trackSpot(24)")
ab mouse move ${=from//\"/} >/dev/null
ab mouse down >/dev/null
ab mouse move ${=to//\"/} >/dev/null
ab mouse up >/dev/null
expect "拖那条进度：松手在哪，画面、亮着的那段字就在哪" "Math.abs($P.now().currentTime - 24) < 0.2 && $P.together()"
ab eval "$P.act('取消静音').click(); document.activeElement.blur()" >/dev/null
expect "出声" "!$P.now().muted && !!$P.act('静音')"
ab press ArrowRight >/dev/null
expect "→：换下一条，从头放起；开过声音的，这条也出声（防：每条都要重新开一回）" \
  "$P.still() && $P.parted(28) === true && $P.title() === '茶杯里的海' && !$P.now().paused && $P.now().currentTime < 15 && !$P.now().muted \
    || JSON.stringify([$P.title(), $P.now()?.muted, $P.now()?.currentTime])"
expect "没分段的：字全是黑的，没有时间可点" "!$P.inside('.prompt-clock') && !$P.inside('.prompt-beat')"
ab press ArrowLeft >/dev/null
expect "←：换回来" "$P.still() && $P.title() === '纸船过港'"
ab eval "$P.inside('.prompt-from').click()" >/dev/null
expect "点作者：到原来那条收藏" "!$S.\$('.prompt-pane') && $S.detail() !== 'none'"
ab eval "$P.press('BracketLeft', { key: '[', metaKey: true })" >/dev/null
expect "「‹」回来：那条还开着，停在头上等人点（防：一回来自己响起来）" "$P.still() && $P.title() === '纸船过港' && $P.now().paused && $P.now().readyState > 1"
ab press Escape >/dev/null
expect "Esc：合上，回到墙上" "$P.still() && !$S.\$('.prompt-unfold')"
ab eval "$P.openFilm(0)" >/dev/null
expect "再点开（检查自己的准备）" "$P.still() && $P.title() === '纸船过港'"
ab eval "$P.openFilm(0)" >/dev/null
expect "又点展开着的那一格：收起" "$P.still() && !$S.\$('.prompt-unfold')"
no_page_errors "视频提示词：展开"
fi

if section 3 放不了的; then
ab set viewport 1440 900 >/dev/null
films_page "?prompts=0&films=14"
only 两个结局 10
expect "一条里两段视频：先放头一段" "$P.still() && !$P.now().paused && $P.inside('.prompt-clips [aria-current]').textContent === '1'"
ab eval "window.__first = $P.inside('.prompt-track img').src; $P.act('第 2 段视频').click()" >/dev/null
expect "点 2：换成第二段，从头放" \
  "$P.still() && $P.inside('.prompt-clips [aria-current]').textContent === '2' && $P.inside('.prompt-track img').src !== window.__first && !$P.now().paused"
only 末班车 5
expect "平台没给视频的：左边是封面，写着没有视频，没有播放那一行（防：摆着一颗点不动的播放键）；底下一段段列着在演什么" \
  "$P.still() && $P.inside('.prompt-screen').textContent === '没有视频' && !!$P.inside('.prompt-screen img') && !$P.now() && !$P.inside('.prompt-play-bar') \
    && $P.inside('.prompt-beats').textContent === [2, 7, 12].map((at) => $P.saysAt(5, at)).join('') || $P.inside('.prompt-beats')?.textContent"
ab eval "$P.inside('.prompt-beats li:nth-child(2) button').click()" >/dev/null
expect "点第二段：右边那一段亮着，别的退成灰的" "$P.inside('.prompt-beat[data-on]')?.dataset.beat === '1' && $P.litShown() === true"
ab eval "$P.act('复制提示词').click()" >/dev/null
expect "字照样能复制" "$P.copied() === $P.of($P.film(5)).text"
only 火柴 12
expect "连封面都没有的：只有字" "$P.still() && !$P.inside('.prompt-screen') && $P.inside('.prompt-text').textContent === $P.of($P.film(12)).text"

films_page "?prompts=0&films=14" true
ab eval "$P.openFilm(0)" >/dev/null
expect "视频打不开、文件不见了：照实写，留着那一格画面，播放键点不动（防：一块黑，不知道怎么了）" \
  "$P.still() && $P.inside('.prompt-screen').textContent === '视频无法播放' && !!$P.inside('.prompt-screen img') && $P.act('播放').disabled"
ab eval "$P.act('复制提示词').click()" >/dev/null
expect "字照样能看、能复制" "$P.copied() === $P.of($P.film(0)).text && $P.inside('.prompt-text').textContent === $P.of($P.film(0)).text"
no_page_errors "视频提示词：放不了的"
fi

if section 4 搜和各种宽; then
ab set viewport 1440 900 >/dev/null
films_page "?prompts=0&films=14"
ab eval "$P.seek('尾巴尖')" >/dev/null
expect "搜的词写在全文里：只剩这一条，名字底下露出那一处，标黄（防：看不出为什么是它）" \
  "$P.still() && $P.cells().length === 1 && $P.film(0).querySelector('.prompt-film-foot mark')?.textContent === '尾巴尖' || String($P.cells().length)"
ab eval "$P.seek('')" >/dev/null

for size in "2082 1229" "1140 760" "760 700" "520 600"; do
  ab set viewport ${=size} >/dev/null
  expect "窗口 ${size/ /×}：照样排得齐，左右留的一样宽；四个字都在，和右边的按钮不叠着" \
    "$P.still() && innerWidth === ${size% *} && $P.cells().length > 0 && $P.even() && $P.tidy() === true && $P.barFits() === true \
      || JSON.stringify([$P.tidy(), $P.barFits()])"
done
ab eval "$P.openFilm(0)" >/dev/null
expect "很窄时画面在上、字在下，都在窗口里" \
  "$P.still() && $P.box($P.inside('.prompt-side')).y >= $P.box($P.inside('.prompt-play')).bottom && $P.box($P.inside('.prompt-side')).right <= innerWidth \
    && $P.box($P.inside('.prompt-play')).right <= innerWidth"
ab press Escape >/dev/null
ab set viewport 1440 900 >/dev/null
expect "放大回来（检查自己的准备）" "$P.still() && innerWidth === 1440 && !$P.panel()"
ab eval "(() => { const one = window.__fakeShell.items.find((each) => each.media.length > 0);
  one.media[0].kind = 'video'; $G.put(one.id, { phase: 'finding' }); })()" >/dev/null
expect "正在来的：最前面先占一格，写着走到哪了，和旁边的名字对得齐" \
  "$P.still() && $P.coming() === '正在找出提示词' && $P.box($S.\$('.prompt-wall [data-coming]')).y === $P.box($P.film(0)).y \
    && $P.box($S.\$('[data-coming] .prompt-film-foot b')).y === $P.box($P.film(0).querySelector('.prompt-film-foot b')).y || String($P.coming())"

films_page "?prompts=0"
expect "一条都没有：说怎么才会有，画着空格子，高矮、间隔和真的一样（防：存进第一条，整页跳一下）" \
  "$S.\$('.prompt-blank h2').textContent === '还没有视频提示词' && $S.\$\$('.prompt-blank-row:first-child > i').length === 3 \
    && Math.round($P.box($S.\$\$('.prompt-blank-row')[1]).y - $P.box($S.\$\$('.prompt-blank-row')[0]).y) === 282 \
    || String($P.box($S.\$\$('.prompt-blank-row')[1]).y - $P.box($S.\$\$('.prompt-blank-row')[0]).y)"
no_page_errors "视频提示词：搜和各种宽"
fi

if section 5 前端; then
ab set viewport 1440 900 >/dev/null
films_page "?prompts=0&webs=4" "$P.playable()" web
expect "工具栏、侧栏都有「前端」，写着几条" "$P.words() === '图片 视频 前端4 文字' && $P.row('web').textContent === '前端4' && $P.lit() === 'web' || $P.words()"
expect "和视频一样一格格排着，名字底下写它做出来是什么样" \
  "$P.still() && $P.cells().length === 4 && $P.tidy() === true && $P.facts(460000) === '能拖着转、滚轮缩放的夜空灯塔。' || JSON.stringify([$P.tidy(), $P.facts(460000)])"
expect "什么画面都没有的：那句话写在格子里，底下说没有画面" \
  "$P.film(459997).querySelector('.prompt-shot-words').textContent === $P.of($P.film(459997)).line && $P.facts(459997) === '没有画面' || $P.facts(459997)"
point "$P.spotOf(460000)"
expect "指着就放演示视频" "$P.live(460000)?.at > 0.2 && $P.live(460000).quiet || JSON.stringify($P.live(460000))"
click_here
expect "点开：接着放，右边写着它做出来是什么样，全文都在" \
  "$P.still() && $P.parted(28) === true && $P.title() === '夜空灯塔' && !$P.now().paused && $P.inside('.prompt-side').textContent.includes('能拖着转、滚轮缩放的夜空灯塔。') \
    && $P.inside('.prompt-text').textContent === $P.of($P.film(460000)).text || JSON.stringify([$P.parted(28), $P.title()])"
ab eval "$P.act('复制提示词').click()" >/dev/null
expect "复制的是全文" "$P.copied() === $P.of($P.film(460000)).text"
ab press Escape >/dev/null
ab eval "$P.kind('image'); $P.seek('唱针')" >/dev/null
expect "在图片那类里搜：「前端」后面写着搜到几条" "$P.words() === '图片 视频 前端1 文字' || $P.words()"
ab eval "$P.seek('')" >/dev/null
no_page_errors "视频提示词：前端"
fi

if section 6 一套; then
ab set viewport 1440 900 >/dev/null
films_page "?prompts=3&steps=1"
expect "先画两张图再做片子的：墙上只露成品，图片那类里不单独露那两张（防：一套拆得七零八落）" "$P.words() === '图片3 视频1 前端 文字' || $P.words()"
expect "写着共几步，前几步的图排在画面角上" \
  "$P.facts(480000) === 'Seedance 2.5 · 共 3 步 · 10 秒' && $P.film(480000).querySelectorAll('.prompt-before img').length === 2 || $P.facts(480000)"
ab eval "$P.openFilm(480000)" >/dev/null
expect "点开：最上面照先后列着每一步，停在成品" \
  "$P.still() && $P.parted(28) === true && $P.title() === '雾里归航' && $P.stepNames() === '第 1 步船长三视图,第 2 步灯塔远景,成品雾里归航' && $P.stepNow() === '成品雾里归航' \
    || JSON.stringify([$P.parted(28), $P.stepNames(), $P.stepNow()])"
ab eval "$P.inside('.prompt-step:nth-child(2) .prompt-step-copy').click()" >/dev/null
expect "每一步右边直接复制，不用点进去" "$P.copied() === $P.list().find((one) => one.id === 479998).text && $P.title() === '雾里归航' || $P.title()"
ab eval "$P.inside('.prompt-step-go').click()" >/dev/null
expect "点第一步：下面换成那张图和它的字，那一排还在" \
  "$P.still() && $P.parted(28) === true && $P.title() === '船长三视图' && $P.stepNow() === '第 1 步船长三视图' && !!$P.inside('.prompt-big img') && !$P.now() \
    || JSON.stringify([$P.parted(28), $P.title(), $P.stepNow()])"
ab eval "$P.press('KeyS')" >/dev/null
expect "S：标的是眼前这一步（防：标到成品上去了）" \
  "$P.list().find((one) => one.id === 479999).starred === true && $P.list().find((one) => one.id === 480000).starred === false"
ab press Escape >/dev/null
expect "Esc：整套收起" "$P.still() && !$P.panel()"

ab eval "$P.kind('image'); $P.seek('深蓝毛衣')" >/dev/null
expect "想单独找一张：搜得到" "$P.still() && $P.cells().map($P.idOf).join() === '479999' || $P.cells().map($P.idOf).join()"
ab eval "$P.seek(''); $G.change([480000], (was) => was.filter((one) => one.id !== 480000))" >/dev/null
expect "成品没有了：前几步回到图片那面墙上（防：两张图从此哪儿都找不到）" "$P.still() && $P.words() === '图片5 视频 前端 文字' && $P.cells().length === 5 || $P.words()"
films_page "?prompts=0&steps=1"
ab eval "$P.kind('image')" >/dev/null
expect "图片全收在成套的里头：说去哪儿找（防：明明有两张，写着还没有图片提示词）" \
  "$P.still() && $S.\$('.prompt-blank').textContent.startsWith('图片提示词都在成套的提示词中点开标有「共几步」的提示词') || $S.\$('.prompts-page').textContent"
no_page_errors "视频提示词：一套"
fi
