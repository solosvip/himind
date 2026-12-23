#!/bin/bash
# GitHub 的 Linux 机器上跑网页、插件检查之前要备好的几样：zsh、中文字体、后台浏览器、网页的依赖和打包。几样互不相干，同时做。
#   setup.sh 网页    四样都要
#   setup.sh 插件    不要网页的依赖和打包
# 检查配置先把上回存着的取回来，再跑这个：有的只接上（几秒），没有的现装（一分钟上下），装好的留在下面几个地方，由检查配置存给下一回：
#   ~/himind-kept、~/.agent-browser/browsers、~/.local/share/fonts/himind、~/.cache/fontconfig、web/node_modules
# 用 bash 写：这时候机器上还没有 zsh。
set -euo pipefail
# 下面会删掉重装后台浏览器：只许在 Linux 机器上跑，别动到谁自己电脑上的那一份
[[ $(uname) == Linux ]] || { echo "✗ setup.sh 只在 GitHub 的 Linux 机器上跑"; exit 2; }
here=$(cd "$(dirname "$0")" && pwd)
web=$(cd "$here/../.." && pwd)
kept=$HOME/himind-kept
fonts=$HOME/.local/share/fonts/himind
browser_tool=0.39.1  # agent-browser 用哪一版：和 Mac 上检查用的一样，换版本两边一起换
packages="zsh zsh-common fonts-noto-cjk fonts-inter fonts-dejavu-core fonts-liberation"
mkdir -p "$kept"

# —— zsh 和字体：从 Ubuntu 的软件源取，拆开只留要的文件，不真的安装（安装要跑一串触发器，字体又大，每回慢好几秒）
zsh_and_fonts() {
  if [[ "$(cat "$kept/packages" 2>/dev/null)" != "$packages" ]]; then
    rm -rf "$kept/system" "$kept/debs" "$fonts"
    mkdir -p "$kept/system" "$kept/debs" "$fonts"
    # 机器上别家的软件源（微软、谷歌）有时拒绝访问，会连累整次更新失败；要的几样都在 Ubuntu 自己的源里，只更新它
    # 限时写在 sudo 里面：用管理员身份跑的，外面那层限时停不掉它
    sudo timeout 20 apt-get update -qq -o Dir::Etc::sourcelist=/etc/apt/sources.list.d/ubuntu.sources -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0 \
      || sudo timeout 15 apt-get update -qq || true
    # shellcheck disable=SC2086
    (cd "$kept/debs" && apt-get download -qq $packages)
    for deb in "$kept"/debs/*.deb; do dpkg-deb -x "$deb" "$kept/system"; done
    find "$kept/system/usr/share/fonts" -type f \( -name '*.ttc' -o -name '*.otf' -o -name '*.ttf' \) -exec mv {} "$fonts/" \;
    rm -rf "$kept/debs" "$kept/system/usr/share/fonts" "$kept/system/usr/share/doc" "$kept/system/usr/share/man"
    echo "$packages" >"$kept/packages"
  fi
  if ! command -v zsh >/dev/null; then
    for top in usr bin etc; do
      # 后面带 /.：/bin 是指到 /usr/bin 的链接，照这样写是往里头放，不会把链接换成文件夹
      if [[ -d $kept/system/$top ]]; then sudo cp -r "$kept/system/$top/." "/$top/"; fi
    done
  fi
  zsh --version
  mkdir -p ~/.config/fontconfig
  cp "$here/fonts.conf" ~/.config/fontconfig/fonts.conf
  if command -v fc-cache >/dev/null; then
    fc-cache "$fonts"
    for asked in "PingFang SC" "Songti SC" "Times New Roman" "SF Mono" sans-serif; do
      echo "  要「$asked」给的是 $(fc-match "$asked" family style)"
    done
  fi
}

# —— 后台浏览器：agent-browser 和它装的 Chrome。直接链到它的本体：npm 装出来的那个命令每一句都先开一回 Node，几千句下来白费几分钟
browser() {
  local tool=$kept/browser-tool chrome
  local native=$tool/node_modules/agent-browser/bin/agent-browser-linux-x64
  if [[ "$("$tool/agent-browser" --version 2>/dev/null)" != "agent-browser $browser_tool" ]]; then
    rm -rf "$tool"
    mkdir -p "$tool"
    npm install --silent --no-audit --no-fund --prefix "$tool" "agent-browser@$browser_tool"
    [[ -x $native ]] || node "$tool/node_modules/agent-browser/scripts/postinstall.js"
    ln -s "$native" "$tool/agent-browser"
  fi
  if [[ -n ${GITHUB_PATH-} ]]; then echo "$tool" >>"$GITHUB_PATH"; fi
  # 只看文件夹在不在不行：装到一半被停掉的也有文件夹。装好的那一下才记
  if [[ ! -e $kept/chrome-installed ]] || ! compgen -G "$HOME/.agent-browser/browsers/chrome-*" >/dev/null; then
    rm -rf "$HOME/.agent-browser/browsers"
    "$tool/agent-browser" install
    touch "$kept/chrome-installed"
  fi
  # 点名用刚装的这一份：机器上自带的正式版 Chrome 不让从命令行装扩展，挑中它的话插件检查一条都过不了；它还跟着机器更新，说变就变
  chrome=$(find "$HOME/.agent-browser/browsers" -type f -name chrome -perm -u+x | sort -V | tail -1)
  [[ -n $chrome ]] || { echo "✗ agent-browser install 装完了，里头却没有 chrome"; return 1; }
  slim "$(dirname "$chrome")" "$(dirname "$native")"
  if [[ -n ${GITHUB_ENV-} ]]; then echo "AGENT_BROWSER_EXECUTABLE_PATH=$chrome" >>"$GITHUB_ENV"; fi
  # Ubuntu 24.04 默认不让没登记过的程序自己开沙箱，Chrome 起不来；放开它，比叫 Chrome 不要沙箱更像平时的样子
  sudo sysctl -q -w kernel.apparmor_restrict_unprivileged_userns=0 || true
  echo "$("$tool/agent-browser" --version)，$("$chrome" --version)"
}

# 存着的每台都要下载一遍，慢的机器要十几秒：检查用不着的不留。每回都清，先取回来的旧的一份也跟着瘦。
#   agent-browser 给别的系统备的程序；Chrome 里放加密影片的组件、中英文以外的界面文字（网页的语言不看它）
slim() {
  local chrome_home=$1 tool_bin=$2
  find "$tool_bin" -type f -name 'agent-browser-*' ! -name agent-browser-linux-x64 -delete
  rm -rf "$chrome_home/WidevineCdm"
  find "$chrome_home/locales" -type f ! -name 'zh-CN*' ! -name 'en-US*' -delete
}

# —— 网页的依赖和打包。依赖照 package-lock.json 的内容认是不是这一份：取代码时文件时间都是新的，照时间认会每回重装
web_built() {
  local lock
  lock=$(sha256sum "$web/package-lock.json" | cut -d' ' -f1)
  if [[ "$(cat "$web/node_modules/.himind-lock" 2>/dev/null)" != "$lock" ]]; then
    (cd "$web" && npm ci --silent --no-audit --no-fund)
    echo "$lock" >"$web/node_modules/.himind-lock"
  fi
  (cd "$web" && npm run -s build)
}

# 只备一样（下面限时跑的就是这个）
if [[ ${1-} == 只备 ]]; then
  from=$SECONDS
  "$2"
  echo "备好 $2：$((SECONDS - from)) 秒"
  exit
fi

# 一样限一分钟，没成从头再来一回：联网的那几步偶尔连着却不来数据（2026-12-23 有一台下载 zsh 和字体干等了 12 分钟），平时从零现装也只要 20 秒。
# 头一回停在哪也印出来
limited() {
  timeout -k 5 60 bash "$here/setup.sh" 只备 "$1" && return
  echo "⚠ $1 头一回没备好（一分钟没完，或者出错了），从头再来一回"
  timeout -k 5 60 bash "$here/setup.sh" 只备 "$1"
}

case ${1-} in
  网页) jobs=(zsh_and_fonts browser web_built) ;;
  插件) jobs=(zsh_and_fonts browser) ;;
  *) echo "要写备哪一种：setup.sh 网页，或 setup.sh 插件"; exit 2 ;;
esac
logs=$(mktemp -d)
pids=()
for job in "${jobs[@]}"; do
  limited "$job" >"$logs/$job" 2>&1 &
  pids+=($!)
done
failed=0
for i in "${!jobs[@]}"; do
  wait "${pids[$i]}" || { failed=1; echo "✗ ${jobs[$i]} 没备好："; }
  cat "$logs/${jobs[$i]}"
done
exit $failed
