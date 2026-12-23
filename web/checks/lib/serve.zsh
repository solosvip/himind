# 检查用的网页服务，只起一个：管排队的起好（serve），把摆网页的文件夹和端口交给各个浏览器（HIMIND_WEB_SITE、HIMIND_WEB_PORT），
# 有的检查要往那个文件夹里放东西，所以两样要一起交。谁起的谁关（server_pid，见 browserCheck.sh 的 cleanup）
site=${HIMIND_WEB_SITE:-$work/site} port=${HIMIND_WEB_PORT-}
server_pid=""
free_port() { python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'; }
serve() {
  [[ -z $port ]] || return 0
  port=$(free_port)
  # 照假外框认的位置摆：打包好的网页在 /web/，新原型在 /新原型/（src/bridge/lib/fake/fakeShell.ts 从 ../新原型/ 读）
  mkdir -p $site
  ln -s $web/dist $site/web
  ln -s $repo/新原型 $site/新原型
  ln -s $web/checks/pages $site/pages  # 公众号的假原版（src/bridge/lib/fake/checkFiles.ts）
  python3 -m http.server --bind 127.0.0.1 --directory $site $port >$work/server.log 2>&1 &
  server_pid=$!
  for _ in {1..50}; do curl -s --max-time 1 -o /dev/null "http://127.0.0.1:$port/web/index.html" && break; sleep 0.1; done
}
