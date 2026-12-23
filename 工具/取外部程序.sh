#!/bin/zsh
# 备份用的 restic（第 1 段第 27 张工单，施工地图「restic 和 rclone 怎么装进 himind」）：从 restic 在 GitHub 的发布页下官方编好的
# Mac（Apple 芯片）版，SHA256 和下面写死的一样才用；解开放进 ~/Library/Caches/himind构建/（不进仓库，下过一次就不再下）。
# 打包应用把它放进 himind.app（Contents/MacOS/restic，和 himind 一起签名）；后台的检查也用它。最后一行印出它的完整路径。
# 写法 zsh、bash 都认：GitHub 的 Linux 机器上没有 zsh，用 bash 跑它。
# 升级 restic：改下面的版本号和 SHA256（发布页 SHA256SUMS 里 restic_<版本>_darwin_arm64.bz2 那一行），再看一眼它的许可变没变（设置「关于」里写着）。
set -euo pipefail
version=0.19.1
# Linux 的两份只给 GitHub 的 Linux 机器跑检查用（SHA256SUMS 里 linux_amd64、linux_arm64 那两行），升级时一起换
case "$(uname -s)-$(uname -m)" in
  Darwin-*) kind=darwin_arm64 sha=7be0a144ccc377880f294204aa271d76e4b79554b42a751151d425ce6ebac143 ;;
  Linux-aarch64) kind=linux_arm64 sha=a5f64aaab53d51e311fa3829124c5b703f2d14cf187d8640b6be3b2b49376465 ;;
  Linux-*) kind=linux_amd64 sha=f415415624dcc452f2a02b8c33641791a8c6d6d3b65bbb3543fcf9a25151585c ;;
esac
dir=${HIMIND_BUILD_CACHE:-$HOME/Library/Caches/himind构建}/restic-$version
program=$dir/restic
if [[ ! -x $program ]]; then
  mkdir -p $dir
  tmp=$(mktemp -d)
  trap 'rm -rf $tmp' EXIT
  url=https://github.com/restic/restic/releases/download/v$version/restic_${version}_$kind.bz2
  # 连着却不来数据的（15 秒里每秒不到 1000 字节）停掉重来，不然会一直干等
  curl -fsSL --connect-timeout 15 --speed-limit 1000 --speed-time 15 --retry 3 -o $tmp/restic.bz2 $url || { printf '%s\n' "没下到 restic：$url" >&2; exit 1; }
  got=$(shasum -a 256 $tmp/restic.bz2)
  got=${got%% *}
  [[ $got == $sha ]] || { printf '%s\n' "下到的 restic 和写死的 SHA256 对不上（下到的是 $got），不用" >&2; exit 1; }
  bunzip2 -c $tmp/restic.bz2 >$tmp/restic
  chmod +x $tmp/restic
  [[ $($tmp/restic version) == "restic $version "* ]] || { printf '%s\n' "解出来的不是 restic $version" >&2; exit 1; }
  mv $tmp/restic $program
fi
printf '%s\n' "$program"
