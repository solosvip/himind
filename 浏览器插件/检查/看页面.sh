# 插件检查里看页面、点页面的小函数（跑检查.sh 一开头 source 进来，各段都用）。
# 用跑检查.sh 的 $session（浏览器会话）、$extension_copy（检查用的插件副本）、$work（临时目录）。
# 电脑很忙时一句命令要好几秒、几十秒才回：看的、等的在这里多给几回，点的、打开的只跑一回。
# 装扩展时 agent-browser 自己会开有窗口的浏览器：窗口出现在屏幕上，用户的鼠标移过去就打断悬停类检查（本机实测连挂两次）。
# 把 Chrome 的新无窗口模式（支持扩展）直接交给浏览器，整个检查在后台跑，不占屏幕、不受鼠标影响。
ab_once() { AGENT_BROWSER_SESSION="$session" agent-browser --extension "$extension_copy" --args --headless=new "$@"; }
# 「等」（ab wait）只看不动，没等到就接着等，最多 4 回，哪回等到都算：电脑很忙时，agent-browser 25 秒就说没等到、30 秒没回话就断
# （os error 35，写死的，待定 83），其实条件早就成立了（2026-12-23 #669 的 CI）。点、打开这类会动的照旧只跑一回
ab() {
  [[ $1 == wait ]] || { ab_once "$@"; return; }
  local said
  for _ in {1..4}; do said=$(ab_once "$@" 2>&1) && return; done
  print -ru2 -- "$said"
  return 1
}
# 看一眼页面上的值（表达式只看不动）：30 秒没回话断了的再看一眼，最多 4 回
look() {
  local said
  for _ in {1..4}; do
    said=$(ab_once eval "$1" 2>&1) && { print -r -- "$said"; return; }
    [[ $said == *"os error 35"* ]] || break
  done
  print -r -- "$said"
  return 1
}
# 没通过时的页面现场：窗口多大、滚到哪；每个按钮「编号:状态 @离窗口顶多远」，在窗口外的、中心被别的东西盖住的，都标出来。
scene() {
  ab eval "(() => {
    const size = (w, h) => Math.round(w) + 'x' + Math.round(h);
    const buttons = [...document.querySelectorAll('.himind-save-button')].map((b) => {
      const r = b.getBoundingClientRect();
      const shown = r.bottom > 0 && r.top < innerHeight;
      const hit = shown && document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
      const at = hit && hit.closest('[data-case]');
      const note = !shown ? ' 在窗口外' : hit && !b.contains(hit) ? ' 被盖住:' + hit.tagName + (at ? '@' + at.dataset.case : '') : '';
      return b.dataset.himindId + ':' + b.dataset.state + ' @' + Math.round(r.top) + note;
    });
    const sizes = size(innerWidth, innerHeight) + ' 外框 ' + size(outerWidth, outerHeight) + ' 可见 ' + size(visualViewport.width, visualViewport.height);
    return JSON.stringify({ page: location.pathname, visibility: document.visibilityState, window: sizes, scrollY,
      cardClicks: window.cardClickCount, toast: document.getElementById('himind-toast')?.textContent, buttons });
  })()"
}
# 没过一条就停。HIMIND_PLUGIN_KEEP_GOING=6：印了 ✗ 接着往下走，第 6 条才停，换机器、换浏览器时一趟看全哪些没过（最后照样算没过，见 跑检查.sh 末尾）
missed=0
miss() { print -r -- "✗ $1"; (( ++missed < ${HIMIND_PLUGIN_KEEP_GOING:-1} )); }
check() {
  local name=$1 expression=$2 output
  output=$(look "$expression") || { miss "$name：$output" && return 0; return 1; }
  [[ "$output" == "true" ]] || { miss "$name：实际 $output" && return 0; return 1; }
  print -r -- "✓ $name"
}
button() { print -r -- "document.querySelector(\"[data-case='$1'] .himind-save-button\")"; }
# 点击、悬停前先把元素滚到窗口正中：agent-browser 只看元素顶边在不在窗口里，按钮只露出一两像素时它不滚动、直接点中心，
# 就点到窗口外去了（GitHub 上 557 高的窗口里实测，点击丢了、什么都没发生）。
act() { ab scrollintoview "$2" >/dev/null && ab "$1" "$2" >/dev/null; }
state_is() {
  local now="$(button $1)?.dataset.state"
  ab wait --fn "$now === '$2'" >/dev/null && return
  print -r -- "✗ 等 $1 变成 $2 超时，实际：$(look "$now + ' / ' + document.getElementById('himind-toast')?.textContent")"
  cat "$work/backend.log"
  return 1
}
# 等到条件成立（结果要正好是 true，返回诊断文字不算）；超时就和 check 一样报出实际值。
expect() { ab wait --fn "($2) === true" >/dev/null 2>&1 || true; check "$1" "$2"; }
# 这几条推文的按钮全是蓝勾（长文上下两个操作栏各一个，都要是）。
all_saved() {
  print -r -- "[$(printf "'%s'," "$@")].every((id) => {
    const found = document.querySelectorAll(\"[data-case='\" + id + \"'] .himind-save-button\");
    return found.length > 0 && [...found].every((b) => b.dataset.state === 'saved');
  })"
}
# 这一页上说过这句提示没有（记提示.js 记着，一闪就过的也算；认过的不再认第二回）
toast_asked=0
toast_has() {
  toast_asked=$((toast_asked + 1))
  ab wait --fn "globalThis.himindSeen?.heard($toast_asked, '$1')" >/dev/null && return
  print -r -- "✗ 等提示「$1」超时，这一页上说过的：$(look "JSON.stringify(globalThis.himindSeen?.said)")"
  return 1
}
# 新版推特（2026-12）那一排：按钮跟在分享后面、在同一格里，图标和分享的竖直居中对齐、中心隔一个方格（$3，推特自己图标的间距），
# 按钮那格的右边就是操作栏的右边，图标 $2 px。
aligned() {
  print -r -- "(() => { const bar=document.querySelector(\"$1\"); const share=bar.querySelector('[data-engagement-action=share]');
    const mine=share.parentElement.lastElementChild; if (!mine?.classList.contains('himind-save-button')) return 'not-last';
    const s=share.querySelector('svg').getBoundingClientRect(), icon=mine.querySelector('svg').getBoundingClientRect(), box=mine.getBoundingClientRect();
    const dy=Math.abs((icon.top+icon.height/2)-(s.top+s.height/2)), dx=(icon.left+icon.width/2)-(s.left+s.width/2);
    const edge=bar.getBoundingClientRect().right-box.right;
    const fine=dy<0.5 && Math.abs(dx-$3)<0.5 && Math.abs(edge)<0.5 && Math.abs(icon.width-$2)<0.01 && box.width===$3;
    return fine ? true : JSON.stringify({dy,dx,edge,w:icon.width,box:box.width}); })()"
}
