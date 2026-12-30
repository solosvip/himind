# 网页检查：主题页左边列着的来源（browserCheck.sh 拼进来跑，自己开页）。?kbsites=12 是查得细的一页，原始出处多了十二处（fakeKnowledgeTopic.ts）。
# 一组多过八处的先收着：点中的句子用到收着的，亮的是「还有几处」那一行，线也从它牵出去；展开、收起时正文不动。
# 后面一段（?kbsame=1&kbwrong=4）：同一个人的几条、没写作者的几条认得出是哪条；有误的几句太多时先收着。每个 ✓ 后面写着它防什么问题。
U=window.__uses
source $here/lib/knowledgePages.zsh

# 走进一个查得细的主题；$1 是窗口多大，$2 是页面地址后面带什么
to_sites() {
  to_kb "${2:-&kbsites=12}" knowledgeUsesHelpers.js
  ab set viewport ${1%x*} ${1#*x} >/dev/null
  to_page .kt-trunk '.kt-limb .kt-row'
  to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-art
}
list="$U.q('ol[data-group=原始出处]')"
rows="$U.all('li', $list).map((one) => one.textContent)"
more="$U.q('.tp-src-more button')"
lit="$U.all('li[data-site][data-on]').map((one) => one.textContent).join()"
# 点中的那一句的依据：每一样都在那一栏里头，查过的网页名字没被截掉（「咖啡论坛」那一处的名字带一长串说明）
fits="(() => { const box = $U.q('.tp-proof'), edge = box.getBoundingClientRect().right + 0.6, names = $U.all('ul .tp-from > span:not(.icon)', box);
  const out = $U.all('*', box).filter((one) => one.getBoundingClientRect().right > edge).map((one) => one.textContent.slice(0, 20));
  const long = names.find((one) => one.textContent.includes('大滤杯'));
  return (!out.length && !!long && long.getClientRects().length === 1 && long.scrollWidth <= long.clientWidth + 1) || out.join('；') || '名字没写全'; })()"
# 名字右边那一截有没有画着线
wired() { print -r -- "(() => { const row = $U.all('.tp-src li').find((one) => one.textContent === '$1'), c = $U.q('.tp-vine');
  const { right, top, height } = row.getBoundingClientRect(), at = c.getBoundingClientRect(), k = c.width / at.width;
  const seen = c.getContext('2d').getImageData((right - at.left + 8) * k, (top + height / 2 - at.top - 2) * k, 4 * k, 4 * k);
  return seen.data.some((one, i) => i % 4 === 3 && one > 0); })()"; }
five='第 1 份说明书、第 2 份说明书、第 3 份说明书、第 4 份说明书、第 5 份说明书'

to_sites 1440x900
check "多过八处的先列五处，剩下的收成一行，写着还有几处；不多的一组照旧列全（防：查得细的一页，左边一长条几十个网站，目录掉到一屏以外）" \
  "($U.q('h4[data-group=原始出处]').textContent === '原始出处 13 处' && $rows.join('、') === '$five、还有 8 处' && $U.all('.tp-src-more').length === 1) || $rows.join('、')"
ab eval "$U.q('.tp-wrong button').click()" >/dev/null
expect "点中的句子用到收着的那几处：亮的是「还有 8 处」（防：点了一句，左边没有一处亮，看不出查没查过）" "$lit === '还有 8 处,咖啡论坛' || $lit"
expect "依据里网站的名字写全，长的折行，不伸出那一栏（防：「测的是哪一版」截掉了看不出来，字伸到窗口外面）" "$fits"
expect "线从「还有 8 处」牵出去，没用到的几处不牵" "$(wired '还有 8 处') && $(wired 咖啡论坛) && !$(wired '第 1 份说明书')"
check "点「还有 8 处」：一点点露出来，正文一直在原处（防：左边一展开，正读着的字跟着跳）" \
  "$U.still(() => $more.click(), () => $U.q('.tp-art h2'))"
expect "都列出来了，按钮换成「收起」，亮的是用到的那一处，线从它牵出去（防：展开以后线还连着老地方）" \
  "($rows.length === 14 && $rows.at(-1) === '收起' && $lit === '冲煮说明书,咖啡论坛' && $(wired 冲煮说明书) && !$(wired 收起)) || $rows.join('、') + $lit"
to_page '.tp-src button.tp-from' .or-sheet
check "看原文那一页，左边也先收着（防：同一份名单，换一页又是一长条）" "$rows.join('、') === '$five、还有 8 处' || $rows.join('、')"
ab eval "document.querySelector('.list-pane [data-act=back], .list-pane .tb button[aria-label^=返回]').click()" >/dev/null
expect "回到主题页，展开着的还展开着" "!$U.q('.or-sheet') && $rows.length === 14"
check "点「收起」：一点点收回去" "$U.heights(() => $more.click(), () => $list).then((many) => many > 3 || many)"
expect "收完又是五处加一行，线接回这一行（防：收走的那几行留下一截线）" "$rows.join('、') === '$five、还有 8 处' && $(wired '还有 8 处')"

# 窗口窄，名单排在正文前面
to_sites 1100x700
ab eval "$more.click()" >/dev/null
expect "窗口窄、名单排在正文前面，一样能展开" "$rows.length === 14 && !!$U.q('.tp-src-below .tp-src-more')"
ab eval "$U.roll($U.q('.tp-part'), 200)" >/dev/null
check "滚到正文再收起：正读着的字不动（防：上面一收，整页往上跳）" "$U.still(() => $more.click(), () => $U.q('.tp-part'))"
expect "收回去了" "$rows.join('、') === '$five、还有 8 处'"
ab eval "$U.q('.tp-wrong button').click()" >/dev/null
expect "依据那一栏窄了，网站的名字照样写全、不伸出去" "$fits"
no_page_errors "知识库：主题页的来源"

# 分得清是哪条、哪几处点了去浏览器；有误的几句太多
to_sites 1440x900 '&kbsame=1&kbwrong=4'
named="$U.all('[data-group=items] .tp-from').map((one) => [...one.children].slice(1).map((el) => el.textContent.replace(/\\d+日$/, '某日')).join('｜')).join('、')"
names='工具箱阿木｜10月某日｜手冲…发酸怎么办、我的烘豆记录｜10月某日、工具箱阿木｜11月某日｜手冲…滴得太快怎么办、周末烘豆｜原文已删'
check "同一个人写的几条，名字下面写着标题，一样的开头收掉；没写作者的写标题（防：几行一模一样，都是「文件 10月19日」）" "$named === '$names' || $named"
out="$U.all('.tp-src li, .tp-src-below li').map((one) => [one, [...one.querySelectorAll('.icon')].slice(1).map((el) => getComputedStyle(el).opacity).join()])"
check "点了去浏览器的几处，末尾有个朝外的箭头，指着才现；收藏没有（防：一排都长得一样，点了才知道哪几个会跳去浏览器）" \
  "$out.every(([one, seen]) => seen === (one.dataset.site === undefined ? '' : '0'))"
ab hover '.tp-src li[data-site] .tp-from' >/dev/null
expect "指着一处，它的箭头现出来，别的没有" "$out.filter(([one]) => one.dataset.site !== undefined).map(([, seen]) => seen).join('') === '1000'"

wrong="$U.all('.tp-wrong s').map((one) => one.textContent).join('、')"
fold="$U.q('.tp-wrong ~ .tp-gone button')"
check "有误的几句多过两句的，先露头一句，其余收成一行；第一屏看得到正文（防：一打开满眼都是划掉的字）" \
  "$wrong === '闷蒸要够一分钟，香气才出得来' && $fold.textContent === '还有 4 句有误' && $U.q('.tp-part').getBoundingClientRect().top < innerHeight - 90"
ab eval "$U.all('.tp-twig [data-mark=wrong] button').at(-1).click()" >/dev/null
expect "点题目下面收着的那一句的叶子：露出来，点中它，旁边是它的依据（防：点了没反应，那一句还藏着）" \
  "$U.q('.tp-wrong [aria-pressed=true] s')?.textContent === '泡沫越多说明豆子越好' && $fold.textContent === '收起' && $U.q('.tp-proof').textContent.includes('自己对着喝过')"
expect "（滑到那一句，停稳了）" \
  "(async () => { const view = $U.q('.tp-scroll'), at = view.scrollTop; await new Promise((done) => setTimeout(done, 200));
    return at > 0 && view.scrollTop === at; })()"
check "收起：按钮留在原处，下面正读着的字不动（防：上面一收，整页往上跳）" "$U.still(() => $fold.click(), () => $U.q('.tp-part'))"
expect "点着的换回露着的头一句，旁边跟着换（防：那一句没了，依据还挂在旁边，线牵到半空）" \
  "$wrong === '闷蒸要够一分钟，香气才出得来' && $U.q('.tp-wrong [aria-pressed=true] s') && $U.q('.tp-proof').textContent.includes('冲煮说明书')"

to_sites 760x900 '&kbsame=1&kbwrong=4'
flat="(() => { const top = (one) => one.getBoundingClientRect().top;
  const rows = [...Map.groupBy($U.all('.tp-src-below .tp-from'), (one) => Math.round(top(one))).values()];
  const mixed = rows.some((row) => row.length > 1 && new Set(row.map((one) => one.offsetHeight)).size > 1);
  return mixed && rows.every((row) => new Set(row.map((one) => top($U.q('span:not(.icon)', one)))).size === 1); })()"
check "名单横着排：带标题的和不带的，名字在一条线上（防：高低差一点，看着没对齐）" "$flat"
check "依据紧跟着点中的那一句，「还有几句」在它下面（防：那一行夹在话和依据中间）" \
  "$U.q('.tp-wrong').nextElementSibling.matches('.tp-proof') && $U.q('.tp-proof').getBoundingClientRect().bottom < $fold.getBoundingClientRect().top"
no_page_errors "知识库：来源分得清、有误的几句太多"
