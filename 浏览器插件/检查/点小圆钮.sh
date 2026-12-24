# 网页右下角那颗小圆钮怎么找、怎么点、怎么等（网页端到端.sh、GitHub端到端.sh 各自 source 进来）。
# 小圆钮装在关着的一层里，网页和检查都看不进去；检查用的插件副本把那一层改成看得进去的（跑检查.sh 造副本那一段），别的和正式的一样。
web_root="document.querySelector('himind-dot').shadowRoot"
web_button="$web_root.querySelector('.himind-save-button')"
# 点小圆钮的正中（它在隔开的那一层里，按选择器点不到）
web_click() {
  local at n
  # 鼠标真停在它上面了再按：刚打开的网页，底下是别家的框时，头一下会落进框里，按了没反应（2026-12-23）。来回挪 1 像素，挪动了才重新算停在谁上面
  for n in {1..50}; do
    at=$(ab eval "((r) => Math.round(r.left + r.width / 2 + $(( n % 2 ))) + ' ' + Math.round(r.top + r.height / 2))($web_button.getBoundingClientRect())")
    at=${at//\"/}
    ab mouse move ${=at} >/dev/null
    [[ $(ab eval "$web_button.matches(':hover')") != true ]] || break
    sleep 0.1
  done
  ab mouse down >/dev/null
  ab mouse up >/dev/null
}
web_text="($web_root.getElementById('himind-toast')?.textContent || '')"
web_state() {
  ab wait --fn "$web_button?.dataset.state === '$1'" >/dev/null && return
  print -r -- "✗ 小圆钮没变成 $1：$(ab eval "$web_button?.dataset.state + ' ' + $web_text")"
  return 1
}
web_toast() {
  ab wait --fn "$web_text.includes('$1')" >/dev/null && return
  print -r -- "✗ 提示不是「$1」：$(ab eval "$web_text")"
  return 1
}
