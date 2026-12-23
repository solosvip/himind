#!/bin/zsh
# 编出原生外框（HiMindApp），拼成 /tmp/himind-验证/HiMind验证.app，把原型的网页拷进去，只在本机试用（自签名，不公证）。
# 放在 /tmp 不放「文稿」里：应用读「文稿」系统要弹窗问，每编一次签名就变、每次都问
#   实验/外壳验证/拼应用.sh [原型|新原型，默认 原型]
# 打开（在后台，不抢前台）：
#   open -g /tmp/himind-验证/HiMind验证.app --args --keep-rendering --layers native
# --layers native 是现在的排法：系统玻璃、没有内容板（docs/adr/0008），侧栏是网页自己画的；加 --layout board 是旧排法，
# 加 --sidebar system 是原生侧栏，都是对照用。其余参数见 外框/主程序.swift 开头
set -eu
here=${0:A:h}
cd $here
swift build -c release --product HiMindApp
app=/tmp/himind-验证/HiMind验证.app
rm -rf $app
mkdir -p $app/Contents/MacOS $app/Contents/Resources/网页
cp .build/release/HiMindApp $app/Contents/MacOS/HiMindApp
proto=${1:-原型}
cp ${here:h:h}/$proto/*.(html|js|css) $app/Contents/Resources/网页/
cat > $app/Contents/Info.plist <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>local.himind.shellcheck</string>
  <key>CFBundleName</key><string>HiMind验证</string>
  <key>CFBundleExecutable</key><string>HiMindApp</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.0.1</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
EOF
codesign --force --sign - $app
print -r -- $app
