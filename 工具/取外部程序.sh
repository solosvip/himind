#!/bin/zsh
# 备份用的 restic（第 1 段第 27 张工单，施工地图「restic 和 rclone 怎么装进 himind」）：从 restic 在 GitHub 的发布页下官方编好的
# Mac（Apple 芯片）版，SHA256 和下面写死的一样才用；解开放进 ~/Library/Caches/himind构建/（不进仓库，下过一次就不再下）。
# 打包应用把它放进 himind.app（Contents/MacOS/restic，和 himind 一起签名）；后台的检查也用它。最后一行印出它的完整路径。
# 升级 restic：改下面的版本号和 SHA256（发布页 SHA256SUMS 里 restic_<版本>_darwin_arm64.bz2 那一行），再看一眼它的许可变没变（设置「关于」里写着）。
set -euo pipefail
version=0.19.1
sha=7be0a144ccc377880f294204aa271d76e4b79554b42a751151d425ce6ebac143
dir=${HIMIND_BUILD_CACHE:-$HOME/Library/Caches/himind构建}/restic-$version
program=$dir/restic
if [[ ! -x $program ]]; then
  mkdir -p $dir
  tmp=$(mktemp -d)
  trap 'rm -rf $tmp' EXIT
  url=https://github.com/restic/restic/releases/download/v$version/restic_${version}_darwin_arm64.bz2
  curl -fsSL --retry 3 -o $tmp/restic.bz2 $url || { print -u2 -r -- "没下到 restic：$url"; exit 1; }
  got=$(shasum -a 256 $tmp/restic.bz2)
  got=${got%% *}
  [[ $got == $sha ]] || { print -u2 -r -- "下到的 restic 和写死的 SHA256 对不上（下到的是 $got），不用"; exit 1; }
  bunzip2 -c $tmp/restic.bz2 >$tmp/restic
  chmod +x $tmp/restic
  [[ $($tmp/restic version) == "restic $version "* ]] || { print -u2 -r -- "解出来的不是 restic $version"; exit 1; }
  mv $tmp/restic $program
fi
print -r -- $program
