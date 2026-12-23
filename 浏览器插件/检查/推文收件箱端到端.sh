# 插件检查的「收件箱里的推文」那一段（公众号这条线第 17 张；跑检查.sh 在公众号那一段后面 source 进来，用它的浏览器、后台和小函数）。
# himind 设置里「收件箱里的推文」开着、这条推文在收件箱里等着：从收件箱在 Chrome 里打开它（地址是它自己的 /status/ 页），插件放好按钮就存；
# 不在收件箱里的、开关关着的不存。只对着假后台跑：真后台的收件箱要手机发来才有，那一半 Swift 的检查管（InboxTweetTests）。
if [[ -z $real ]]; then
  start_fake
  rm -f "$data_dir/autosave_asks.json"
  # 301 是首页上转推卡里的原文，前面的检查没存过它
  print -r -- '{"wechat": false, "x": true, "waiting": ["301"]}' >"$data_dir/auto_save.json"
  ab open "http://127.0.0.1:$page_port/origin/status/301" >/dev/null
  ab wait --fn "window.homeReady === true && !!$(button 301)" >/dev/null
  toast_has "已保存 @origin"
  state_is 301 saved
  saved_on_backend 301 <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["action"] == "save", ("防：自动存的没到后台、或当成重新抓取", saved and saved["action"])
PY
  asks=$(cat "$data_dir/autosave_asks.json")
  [[ $asks == '["301"]' ]] || { print -r -- "✗ 只该问打开的那一条（301），实际问了：$asks"; exit 1; }
  print -r -- "✓ 收件箱里的推文：开关开着、它在收件箱里等着，打开它的页面不用点就存；同一页上别的推文不问也不存（防：从收件箱打开还得自己点；把整页都存了）"

  # 下面要一条存过的：平时推特那一段存过 100，单独跑这一段、从这一段接着跑时先存上
  if ! grep -q '"100"' "$data_dir/collected.json"; then
    act click "[data-case='100'] .himind-save-button"
    state_is 100 saved
  fi
  rm -f "$data_dir/autosave_asks.json"
  ab open "http://127.0.0.1:$page_port/tester_a/status/100" >/dev/null
  ab wait --fn "window.homeReady === true && $(button 100)?.dataset.state === 'saved'" >/dev/null
  soon test -f "$data_dir/autosave_asks.json" || true
  [[ $(cat "$data_dir/autosave_asks.json" 2>/dev/null) == '["100"]' ]] || { print -r -- "✗ 打开 100 时没问它在不在收件箱里"; exit 1; }
  sleep 0.5
  toast="document.getElementById('himind-toast')"
  check "收件箱里的推文：不在收件箱里的那条打开了也不存、不出提示（防：在 X 上平常浏览的推文也自动存）" "!$toast || $toast.style.visibility !== 'visible'"

  # 放回原样：301 算没存过、开关关上。后面「自己更新」那段刷新后挑第一个没存的去点，要挑到首页上存得了的 301
  # （不放回就挑到 801：它是回复，首页上没有它那串的第一条，存不了；本机自测撞到过）
  stop_backend
  python3 -c 'import json, sys; p = sys.argv[1]; d = json.load(open(p)); d.pop("301"); open(p, "w").write(json.dumps(d, ensure_ascii=False, indent=2))' \
    "$data_dir/collected.json"
  rm -f "$data_dir/auto_save.json" "$data_dir/autosave_asks.json"
  start_fake
fi
