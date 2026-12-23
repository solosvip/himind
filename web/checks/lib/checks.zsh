# 一次问好几条：页面停着不动时挨着的几条 check 合成一句话问，省下一条一条开命令的工夫（设置十页各九条，一条一条问要开一百多回）。
# 每条印的、没过时怎么停都和 check 一样。
#   checks "先做什么" "名字一" "条件一" "名字二" "条件二" …
# 先做什么：网页里的一句，做完、等到了再查（比如 await $T.goPage('模型')）；没有就写空的 ""。它没做成，后面几条都算没过。
checks() {
  local first=$1 looks="" output name value
  local -a names values
  local -i i
  shift
  for name value in "$@"; do names+=("$name"); looks+="() => ($value), "; done
  output=$(ab eval "(async () => {
    try { $first } catch (error) { return '前一步没做成：' + error; }
    const out = [];
    for (const look of [$looks]) {
      try { const got = await look(); out.push(got === true ? 'true' : JSON.stringify(got) ?? String(got)); } catch (error) { out.push('出错了：' + error); }
    }
    return out.join('⏎');
  })()" 2>&1) || output="没问成：$output"
  values=("${(@s:⏎:)${${output#\"}%\"}}")
  if (( $#values != $#names )); then
    miss "$names[1]（和一起查的共 $#names 条）：${output:0:600}" && return 0
    return 1
  fi
  for (( i = 1; i <= $#names; i++ )); do
    if [[ $values[i] == true ]]; then passed "$names[i]"; else miss "$names[i]：实际 ${values[i]//\\\"/\"}" || return 1; fi
  done
}

# 一句条件，交给页面自己盯到成立（expect 用，拼好的放在 REPLY）：30 毫秒看一眼，成立了隔两帧再看一遍，两遍都成立才回 true；
# 5 秒还没有就回 false，外面接着问（页面这时候可能正换到另一页，盯的那句跟着没了）。
# 原来是开一个 ab wait 每 0.1 秒问一回、成立了再开一个 ab eval 复查：2900 多条里多半一上来就成立，时间全花在来回上（2026-12-23）
watched() {
  REPLY="new Promise((done) => {
    const until = performance.now() + 5000;
    const holds = () => { try { return ($1) === true; } catch { return false; } };
    const later = () => (performance.now() > until ? done(false) : setTimeout(look, 30));
    const look = () => {
      if (!holds()) return later();
      let again = () => { again = () => {}; if (holds()) done(true); else later(); };
      requestAnimationFrame(() => requestAnimationFrame(() => again()));
      setTimeout(() => again(), 200);  // 页面藏着时不出帧
    };
    look();
  })"
}
