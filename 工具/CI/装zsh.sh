#!/bin/bash
# GitHub 的 Linux 机器上没有 zsh，有些检查脚本是用它写的。头一回从 Ubuntu 的软件源取，拆开放进 ~/himind-zsh，由工作流存着；
# 以后取回来直接放好，不到一秒。不用 apt-get install：它要先更新软件源名单，忙时十几秒。
set -euo pipefail
kept=$HOME/himind-zsh
# 只取（下面限时跑的就是这个）：上一回取到一半的先清掉
if [[ ${1-} == 只取 ]]; then
  rm -rf "$kept"
  mkdir -p "$kept"
  debs=$(mktemp -d)
  # 机器上别家的软件源有时拒绝访问，会连累整次更新失败；zsh 在 Ubuntu 自己的源里，只更新它。
  # 限时写在 sudo 里面：用管理员身份跑的，外面那层限时停不掉它
  sudo timeout 20 apt-get update -qq -o Dir::Etc::sourcelist=/etc/apt/sources.list.d/ubuntu.sources -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0
  (cd "$debs" && apt-get download -qq zsh zsh-common)
  for deb in "$debs"/*.deb; do dpkg-deb -x "$deb" "$kept"; done
  rm -rf "$debs" "$kept/usr/share/doc" "$kept/usr/share/man"
  exit
fi
# 软件源偶尔连着却不来数据，能干等十几分钟（2026-12-23 遇到过）：40 秒没完就停掉，从头再来一回
if [[ ! -d $kept/usr ]]; then
  timeout -k 5 40 bash "$0" 只取 || {
    echo "⚠ zsh 头一回没取到（40 秒没完，或者出错了），从头再来一回"
    timeout -k 5 40 bash "$0" 只取
  }
fi
# 后面带 /.：/bin 是指到 /usr/bin 的链接，照这样写是往里头放，不会把链接换成文件夹
for top in usr bin etc; do if [[ -d $kept/$top ]]; then sudo cp -r "$kept/$top/." "/$top/"; fi; done
zsh --version
