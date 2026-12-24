# 网页检查：知识库的五种列表和条目页（browserCheck.sh 拼进来跑，自己开页）。正式版里藏着，?sources=all 才露出来。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪），改样子时拿来和定稿并排看。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots

# 从左栏「知识库」那一组点开一个方向的列表：$1 是方向号，$2 是页面地址里多带的参数
open_list() {
  open_shell "?sources=all${2:-}"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
  ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
  ab wait --fn "!!document.querySelector('[data-kb-row=$1]')" >/dev/null 2>&1 || true
  ab eval "document.querySelector('[data-kb-row=$1]').click()" >/dev/null
  ab wait --fn "!!document.querySelector('.kb-lib')" >/dev/null 2>&1 || true
}
# 看得见的卡片两两压着的几张、伸出滚动区左右的几张
kb_crowded="(() => {
  const page = document.querySelector('.kb-lib-scroll').getBoundingClientRect();
  const boxes = [...document.querySelectorAll('.kb-card')].map((el) => el.getBoundingClientRect());
  const over = boxes.filter((a, i) => boxes.slice(i + 1).some((b) => Math.min(a.right, b.right) - Math.max(a.left, b.left) > 1
    && Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top) > 1)).length;
  return [over, boxes.filter((b) => b.left < page.left - 1 || b.right > page.right + 1).length];
})()"

for size in 1440x900 1100x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  open_list d0000000002
  expect "提示词墙（$size）：卡片摆出来了，组名写在左边（防：点开一片空白）" \
    "document.querySelectorAll('.kb-card').length > 3 && !!document.querySelector('.kb-shelf span')?.textContent"
  sleep 0.6
  check "提示词墙（$size）：卡片两两不压、不出页面（防：高度估错，叠在一起）" "JSON.stringify($kb_crowded) === '[0,0]'"
  ab screenshot "$shots/知识库-提示词墙-$size.png" >/dev/null 2>&1
done

ab set viewport 1440 900 >/dev/null
open_list d0000000002
check "工具栏写着方向名和条数（防：走进来不知道在哪一张列表）" \
  "document.querySelector('.list-pane .tb').textContent.includes('提示词') && document.querySelector('.list-pane .tb').textContent.includes('48')"
ab eval "document.querySelector('.kb-card .kb-copy').click()" >/dev/null
expect "点「复制」：变成「已复制」（防：点了没反应）" "document.querySelector('.kb-card .kb-copy').textContent === '已复制'"
ab eval "document.querySelector('.kb-card .kb-copy').focus()" >/dev/null
check "键盘走到「复制」时它露出来（防：只用键盘的人看不见）" "getComputedStyle(document.querySelector('.kb-card .kb-copy')).opacity === '1'"
ab eval "(() => { const s = document.querySelector('.kb-lib-scroll'); s.scrollTop = s.scrollHeight; })()" >/dev/null
sleep 0.5
ab screenshot "$shots/知识库-提示词墙-到底.png" >/dev/null 2>&1

open_list d0000000002 '&kbentries=30000'
expect "三万条：打开就有卡片（防：等几万张一起画）" "document.querySelectorAll('.kb-card').length > 3"
check "三万条：页面上只画看得见的那些（防：几万张全画出来，滚不动）" "document.querySelectorAll('.kb-card').length < 120"
for step in 1 2 3 4 5 6; do
  ab eval "(() => { const s = document.querySelector('.kb-lib-scroll'); s.scrollTop = s.scrollHeight; })()" >/dev/null
  sleep 0.4
done
expect "三万条：往下滚接着要、接着摆（防：滚到头就停在头两百条）" \
  "Number(document.querySelector('.kb-lib-scroll').scrollHeight) > 20000 && document.querySelectorAll('.kb-card').length > 3"

open_list d0000000002 '&kbentries=0'
expect "一条都没有：说清怎么开始（防：空白一片）" "document.querySelector('.list-pane').textContent.includes('还没有提示词')"
ab screenshot "$shots/知识库-提示词墙-空.png" >/dev/null 2>&1
no_page_errors "知识库：列表页"
