#!/bin/zsh
# 重画浏览器插件的四张图标（浏览器插件/图标/16、32、48、128.png）。
# 改了应用图标（app/Resources/AppIcon.icon）或 浏览器插件/图标/小图标.svg 以后跑一次，四张 PNG 一起提交。
#   48、128：Chrome 扩展程序页那么大，用 Xcode 自带 Icon Composer 的 ictool 照 macOS 26 的画法把应用图标画出来，和程序坞里的一样；
#   16、32：工具栏和扩展菜单那么小（32 是视网膜屏上的 16），用单独简化过、边都对齐整像素的 小图标.svg，系统自带的 sips 转成 PNG。
set -euo pipefail
root=${0:A:h:h}
out=$root/浏览器插件/图标
ictool="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
[[ -x $ictool ]] || { print -r -- "找不到 Xcode 自带的 ictool：$ictool"; exit 1; }
for size in 48 128; do
  $ictool $root/app/Resources/AppIcon.icon --export-image --output-file $out/$size.png --platform macOS --rendition Default \
    --width $size --height $size --scale 1 --design-generation 26 >/dev/null
done
for size in 16 32; do
  sips -s format png -z $size $size $out/小图标.svg --out $out/$size.png >/dev/null
done
print -r -- "画好了：$out/{16,32,48,128}.png"
