# 知识库的一页怎么走进去，等到能看了再往下查。几份知识库检查都用，各自在开头引进来（source $here/lib/knowledgePages.zsh）。

# 打开知识库，停在整棵树上；$1 是页面地址里多带的参数，后面写要装哪几个小工具（web/checks/ 里的文件名）
to_kb() {
  ab set viewport 1440 900 >/dev/null
  open_shell "?sources=all${1:-}"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
  (( $# < 2 )) || ab eval "$(cat $here/${^@[2,-1]})" >/dev/null
  to_page '.sb-nav [data-kb]' .kt-trunk
}
# 选题那张列表切到 $1（未写、已写、已过时），等它换好
to_ideas_of() {
  ab eval "[...document.querySelectorAll('.segmented-option')].find((one) => one.textContent === '$1').click()" >/dev/null
  ab wait --fn "document.querySelector('.kb-pi:not([data-leaving]) .kb-idea-state')?.textContent === '$1'" >/dev/null 2>&1 || true
  steady "document.getElementsByTagName('*').length"
}
# 点 $1，等 $2 出来、走动的过渡放完、页面停稳
to_page() {
  ab wait --fn "!!document.querySelector('$1')" >/dev/null 2>&1 || true
  ab eval "document.querySelector('$1').click()" >/dev/null
  ab wait --fn "!!document.querySelector('$2') && !document.querySelector('.kb-walk')" >/dev/null 2>&1 || true
  steady "document.getElementsByTagName('*').length"
}
