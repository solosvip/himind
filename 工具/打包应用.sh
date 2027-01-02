#!/bin/zsh
# 把外框、后台、网页装成一个 himind 应用。打好的应用路径打在最后一行。
#   工具/打包应用.sh 检查版 | 检查版签名 | 正式版 <放在哪个文件夹>
# 检查版：应用编号 com.suxingxing.himind.check，名字「himind 检查版」——和用户在用的 himind 分开，设置、网页数据、系统权限都不混；
#   不登记开机自启；不签名（只有编译时自带的那层临时签名），只在检查里直接运行里面的程序，不装进「应用程序」。
# 应用里：Contents/MacOS/Shell 外框（打开应用就是它）、Contents/MacOS/Agent 后台、Contents/MacOS/restic 备份程序（工具/取外部程序.sh 下的、核对过 SHA256）、
# Contents/Resources/web 打包好的网页、Contents/Resources/embedding_service.py 向量服务的脚本（搜索第 04 张：后台用资料库里装好的 Python 跑它）、
# Contents/Resources/speech_service.py 语音识别服务的脚本（视频转文字第 03 张，同上）、picture_service.py 认图服务的脚本（图片文字第 01 张，同上）、Assets.car 和 AppIcon.icns 应用图标（见下面编图标那步）、
# Contents/Resources/浏览器插件 浏览器插件（不带它的检查；插件跟着himind走第 01 张：himind 每次启动把它放进自己的固定文件夹，Chrome 装那一份）。
# 声明要读提醒事项时说的那句话（第 1 段第 25 张）：没有这一句系统不弹窗、直接不给；后台在同一个应用里，弹窗写的是 himind。
# 声明是中文应用（待定第 43 张）：系统给网页画的右键菜单、存文件和选文件夹的面板照应用声明的语言画，不声明就当英文应用；后台在同一个应用里，跟着一起。
set -euo pipefail
root=${0:A:h:h}
[[ -n ${2-} && $# == 2 ]] || { print -r -- "用法：工具/打包应用.sh 检查版|检查版签名|正式版 <文件夹>"; exit 2; }
mode=$1
out=${2:A}
[[ -d $out ]] || { print -r -- "没有这个文件夹：$out"; exit 2; }
bundle_id=com.suxingxing.himind.check
name="himind 检查版"
configuration=debug
# 正式版认 himind:// 链接（插件里点「打开 himind」，待定 33）；检查版不认，免得链接打开的是检查版
url_types=
case $mode in
  检查版) ;;
  检查版签名)
    python3 $root/工具/应用签名.py 证书
    configuration=release ;;
  正式版)
    python3 $root/工具/应用签名.py 证书
    bundle_id=com.suxingxing.himind
    name=himind
    url_types='<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>com.suxingxing.himind</string><key>CFBundleURLSchemes</key><array><string>himind</string></array></dict></array>'
    configuration=release ;;
  *) print -r -- "不认识的打包方式：$mode"; exit 2 ;;
esac
version=$(python3 $root/工具/取版本号.py $root/版本管理.md)
build=$(git -C $root rev-parse HEAD)
changes=$(git -C $root diff HEAD -- app web 工具 | shasum -a 256)
build="${build}-${changes%% *}"

restic=$(zsh $root/工具/取外部程序.sh)
# 编 Swift：输出照旧打到终端，同时留一份；编成了就删，没编成留在 /tmp，印出在哪和里面像编译器自己出事的那几行
# （待定 54：装新版时偶发只有一句「Build failed」，前面没有哪个文件哪一行的报错，事后看不到完整输出）
build_swift() {
  local log
  log=$(mktemp /tmp/himind-编译.XXXXXX)
  if swift build "$@" 2>&1 | tee $log >&2; then
    rm -f -- $log
    return 0
  fi
  print -r -- "✗ Swift 没编成，完整输出留在 $log；里面像出事的几行：" >&2
  grep -nE 'error:|Stack dump|[Ss]ignal|LLVM ERROR|Killed|Abort|Segmentation' $log | tail -20 >&2 || true
  return 1
}
if [[ -n ${HIMIND_SWIFT_BIN-} && $configuration == debug ]]; then
  # 工具/跑检查.py 已经统一编好（同时跑的后台检查一直锁着编译目录，再叫 swift build 要等它全跑完）
  bin=$HIMIND_SWIFT_BIN
else
  build_swift --package-path $root/app -c $configuration --product Shell
  build_swift --package-path $root/app -c $configuration --product Agent
  bin=$(swift build --package-path $root/app -c $configuration --show-bin-path)
fi
# 网页打包到自己的临时文件夹，不碰 web/dist：CI 里全链路和网页检查同时跑，网页检查正开着 web/dist 里的那份（工具/跑检查.py）
web_built=$(mktemp -d /tmp/himind-pack-web.XXXXXX)
(cd $root/web && { [[ node_modules/.package-lock.json -nt package-lock.json ]] || npm ci --no-audit --no-fund >&2; } && npm run -s build -- --outDir $web_built --emptyOutDir >&2)

app=$out/$name.app
[[ ! -e $app ]] || { print -r -- "输出位置已有应用，换一个空文件夹：$app"; exit 2; }
mkdir -p $app/Contents/MacOS $app/Contents/Resources
cp $bin/Shell $bin/Agent $restic $app/Contents/MacOS/
cp -R $web_built $app/Contents/Resources/web
rm -rf $web_built
cp $root/app/Sources/Agent/{Semantic/embedding_service,Transcribe/speech_service,Pictures/picture_service}.py $app/Contents/Resources/
# 浏览器插件：检查和访达留下的隐藏文件不带（固定文件夹里那份和它比，多一个 .DS_Store 也会整份换）
plugin=$app/Contents/Resources/浏览器插件
cp -R $root/浏览器插件 $plugin
rm -rf $plugin/检查
find $plugin -name '.*' -delete
[[ -f $plugin/manifest.json && ! -e $plugin/检查 ]] && cmp -s $root/浏览器插件/manifest.json $plugin/manifest.json \
  || { print -r -- "✗ 浏览器插件没拷进应用"; exit 1; }
# 应用图标：app/Resources/AppIcon.icon 是 Icon Composer 的图标文件（macOS 26 的新式图标：几层 SVG 加 icon.json），
# Xcode 的 actool 把它编成 Assets.car（系统照它画浅色、深色、透明、着色几种样子）和 AppIcon.icns（还不认新式图标的地方用）
icon_plist=$(mktemp /tmp/himind-icon.XXXXXX)
xcrun actool $root/app/Resources/AppIcon.icon --compile $app/Contents/Resources --platform macosx --minimum-deployment-target 26.0 \
  --app-icon AppIcon --output-partial-info-plist $icon_plist >&2
rm -f -- $icon_plist
[[ -f $app/Contents/Resources/Assets.car && -f $app/Contents/Resources/AppIcon.icns ]] || { print -r -- "✗ 应用图标没编成（看上面 actool 的输出）"; exit 1; }
cat >$app/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$bundle_id</string>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundleDisplayName</key><string>$name</string>
  <key>CFBundleExecutable</key><string>Shell</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
  <key>CFBundleLocalizations</key><array><string>zh-Hans</string></array>
  <key>HimindBuild</key><string>$build</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSRemindersFullAccessUsageDescription</key><string>iPhone 上选「存到 himind」时，链接会先记入提醒事项的「himind」列表，himind 从中接收后删除。</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  $url_types
</dict>
</plist>
PLIST
plutil -lint -s $app/Contents/Info.plist
if [[ $mode == 正式版 ]]; then
  mkdir -p $app/Contents/Library/LaunchAgents
  cat >$app/Contents/Library/LaunchAgents/com.suxingxing.himind.agent.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.suxingxing.himind.agent</string>
  <key>BundleProgram</key><string>Contents/MacOS/Agent</string>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ProcessType</key><string>Interactive</string>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
</dict></plist>
PLIST
  plutil -lint -s $app/Contents/Library/LaunchAgents/com.suxingxing.himind.agent.plist
fi
[[ $mode == 检查版 ]] || python3 $root/工具/应用签名.py 签名 $app >&2
print -r -- $app
