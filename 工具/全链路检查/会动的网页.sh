# 全链路检查的一段：会动的网页一打开就自己动（网页这条线第 09 张，docs/adr/0021）。跑检查.sh 拼进来跑（source），接在网页.sh 后面，
# 用它存的那一篇（web_item、web_url、web_pick）和跑检查.sh 的 ev、check、expect、$work、$agent_port。
# 照插件那一步来：把编的源代码（交源代码.py）交给 /v1/live，后台在看不见的窗口里断网试放（约 7 秒），放得好才换上。
# 在真窗口里看：框换成 himind-live:// 那个来源，网页自己的程序在跑；它够得到自己存下的，够不到本机接口、himind 自己的界面。
# 框是另一个来源，窗口看不到里面，照网页自己发出来的消息看。最后交一份放不好的，退回定格的原版，后面几段照旧。
hand_live() {
  local code
  code=$(python3 "$here/交源代码.py" "$web_url" $agent_port "$@" \
    | curl -s -o $work/交源代码.txt -w '%{http_code}' -X POST -H 'Origin: chrome-extension://himind-check' \
    -H 'Content-Type: application/octet-stream' --data-binary @- "http://127.0.0.1:$agent_port/v1/live?item=$web_item")
  [[ $code == 200 ]] || { print -r -- "✗ 交网页的源代码没收下（$code）：$(cat $work/交源代码.txt)"; return 1; }
}
hand_live || exit 1
ev "window.__live = []; \
  addEventListener('message', ({ origin, data }) => { if (data?.endToEndLive) window.__live.push([origin, data.endToEndLive, data.got]); }); true" >/dev/null
ev "document.querySelector('.sb-nav [data-source=web]').click(); true" >/dev/null
live_src="document.querySelector('.detail-pane .web-live iframe')?.getAttribute('src')"
expect "交了源代码：后台试放过，原版自己换成会动的那份，不用重新打开（防：试放成了详情还是定格的）" "$live_src?.startsWith('himind-live://blog.example.com.i$web_item/')"
expect "网页自己的程序在跑，自己动（防：存下来停在一刻，按钮点了没反应；不对时印出收到了什么）" \
  "(window.__live.length > 4 && window.__live.at(-1)[1] > window.__live[0][1]) || JSON.stringify(window.__live.slice(-2))"
expect "它够得到自己存下的，够不到本机接口、himind 自己的界面（防：网页里的程序读资料库、连网）" \
  "(() => { const [origin, , got] = window.__live.at(-1) ?? []; \
  const own = origin === 'himind-live://blog.example.com.i$web_item' && got.own === true; \
  return (own && got.api === false && got.app === false) || JSON.stringify([origin, got]); })()"
hand_live 放不好 || exit 1
expect "重新保存的那份放不好：退回定格的原版（防：断了网只剩一句话的也当成会动的，详情一片空白）" \
  "document.querySelector('.detail-pane .web-original iframe')?.getAttribute('src') === 'himind://page/$web_item/' + encodeURIComponent('原版.html')"
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "看完会动的回到 X：列表还是那些推文" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('[data-row=article]')"
