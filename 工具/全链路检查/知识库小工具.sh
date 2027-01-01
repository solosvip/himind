# 全链路检查里走知识库的几段共用的（知识库.sh、自动读.sh 开头 source 它）：点哪、看哪。用 小工具.sh 的 ev、expect、$rows、$author。

# 点一下写着这几个字的（在哪一片里、什么字）；菜单、小窗正在收起的那一份不算
tap() { ev "[...document.querySelectorAll('$1')].find((one) => one.textContent.includes('$2')).click(); true" >/dev/null; }
# 左栏知识库里的一行：tree、recent、waiting
kb_row() { ev "document.querySelector('.sb [data-kb-row=\"$1\"]').click(); true" >/dev/null; }
# 设置「AI 功能」开着：给这一行选上 AI模型.sh 加的那个模型
use_model() {
  ev "document.querySelector('.settings [data-row=$1] button.select').click(); true" >/dev/null
  expect "点开：能选刚加的那个模型" "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].some((one) => one.textContent.includes('fake-model'))"
  tap ".menu:not([data-leaving]) .menu-item" fake-model
  expect "选上：这一行写着它" "document.querySelector('.settings [data-row=$1] button.select .select-value')?.textContent === 'fake-model'"
}
# 详情最底下那本书
book="document.querySelector('.detail-pane .detail-body:not(.detail-ghost) .info-bar [data-act=kb]')"
in_sheet=".sheet-wrap:not([data-leaving]) .sheet"
# 打开这个人存的那一条
open_saved() {
  expect "列表里有 @$1 那一条" "$rows.some((row) => ($author)(row) === '@$1')"
  ev "$rows.find((row) => ($author)(row) === '@$1').click(); true" >/dev/null
  expect "打开 @$1 那一条，最底下有那本书" \
    "document.querySelector('.detail-pane .detail-body:not(.detail-ghost)')?.textContent.includes('$2') === true && $book?.disabled === false"
}
# 主题页的正文里有这几个字的一句。句末几个字和叶子排在一起，一句分成两截：同一处的接起来再找
wrote="((said) => [...document.querySelectorAll('.tp-art .tp-say[data-claim]')].some((one) =>
  [...document.querySelectorAll('.tp-art .tp-say[data-spot=\"' + one.dataset.spot + '\"]')].map((half) => half.textContent).join('').includes(said)))"
# 「最近更新」开着：点开写着这个人的那一回，撤回它
undo_turn() {
  # 点得太早那一页还没列出来（2027-01-01 碰上一回）
  expect "（最近更新里有 @$1 那一回）" "[...document.querySelectorAll('.kb-feed > li')].some((one) => one.textContent.includes('$1'))"
  ev "[...document.querySelectorAll('.kb-feed > li')].find((one) => one.textContent.includes('$1')).querySelector('.kb-feed-it').click(); true" >/dev/null
  expect "点开 @$1 那一回：有「撤回」" "[...document.querySelectorAll('.kb-feed > li[data-on] footer button')].some((one) => one.textContent === '撤回')"
  tap ".kb-feed > li[data-on] footer button" 撤回
  expect "撤回了，记着「已撤回」" "document.querySelector('.kb-feed > li[data-on][data-undone] footer')?.textContent.includes('已撤回') === true"
}
