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
# 一百多串都从这里走进去，所以几步合成一句话问（一步一步问要多开三回命令）；哪一步 25 秒还没等到，照 ab wait 那样印出来
to_page() {
  local said
  said=$(ab eval "(async () => {
    const until = performance.now() + 25000, seen = (one) => document.querySelector(one);
    const when = async (what, ready) => {
      while (!ready()) {
        if (performance.now() > until) throw new Error('等不到：' + what);
        await new Promise((done) => setTimeout(done, 30));
      }
    };
    await when('要点的那一处', () => seen('$1'));
    seen('$1').click();
    await when('要去的那一页', () => seen('$2') && !seen('.kb-walk'));
    let many = 0, since = 0;
    await when('页面停稳', () => {
      const now = document.getElementsByTagName('*').length;
      if (now !== many) [many, since] = [now, performance.now()];
      return performance.now() - since >= 600;
    });
    return true;
  })()" 2>&1) || in_vain to_page "$1 → $2：$said" || true
}
