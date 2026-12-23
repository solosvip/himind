#!/bin/bash
# GitHub 的 Linux 机器跑后台检查前先跑这一份：补上四样只有 Mac 自带、应用和检查里要用的程序。
# 只写几个小文件，不下载、不装东西，不到一秒。Mac 上不用跑，跑了也什么都不做。
#   /usr/bin/ditto              打包、解压 zip（装本地模型、视频工具时用）→ 换成 zip、unzip
#   /usr/bin/chflags            把文件锁住不许删（查「备份开着防删除」时用）→ 换成 chattr，要管理员权限，GitHub 的机器给
#   /usr/libexec/sftp-server    假的备份服务器 → 接到这台机器自己的那个
#   sips                        把图转成 BMP（假向量服务认颜色用）→ 换成 PHP 自带的图库，GitHub 的机器装好了
set -euo pipefail
[[ $(uname -s) == Linux ]] || exit 0

for need in zip unzip chattr php /usr/lib/openssh/sftp-server; do
  command -v "$need" >/dev/null || { echo "这台机器上没有 $need，后台的检查跑不全" >&2; exit 1; }
done

sudo tee /usr/bin/ditto >/dev/null <<'EOF'
#!/bin/bash
# 只认检查里用到的两种写法：ditto -c -k <文件或文件夹> <zip>、ditto -x -k <zip> <文件夹>
export LC_ALL=C.UTF-8
case "$1 $2" in
  "-c -k")
    to=$(realpath -m "$4"); rm -f "$to"
    if [ -d "$3" ]; then cd "$3" && exec zip -qry "$to" .; else exec zip -qj "$to" "$3"; fi ;;
  "-x -k") mkdir -p "$4" && exec unzip -qo "$3" -d "$4" ;;
esac
echo "ditto 的这种写法 Linux 上没有接：$*" >&2
exit 64
EOF

php -r 'exit(function_exists("imagecreatefromwebp") ? 0 : 1);' || { echo "这台机器的 PHP 读不了 WebP，假向量服务认不出图的颜色" >&2; exit 1; }
sudo tee /usr/bin/sips >/dev/null <<'EOF'
#!/bin/bash
# 只认检查里用到的一种写法：sips -s format bmp <图> --out <bmp>；读不出来的退出码不是 0，和 Mac 上一样
[ "$1 $2 $3 $5" = "-s format bmp --out" ] || { echo "sips 的这种写法 Linux 上没有接：$*" >&2; exit 64; }
exec php -r '$image = @imagecreatefromstring(file_get_contents($argv[1])); exit($image && imagebmp($image, $argv[2], false) ? 0 : 1);' -- "$4" "$6"
EOF

sudo tee /usr/bin/chflags >/dev/null <<'EOF'
#!/bin/bash
# 只认检查里用到的写法：chflags [-R] uchg|nouchg <文件…>
[ "$1" = -R ] && shift
case "$1" in uchg) how=+i ;; nouchg) how=-i ;; *) echo "chflags 的这种写法 Linux 上没有接：$*" >&2; exit 64 ;; esac
shift
[ $# -eq 0 ] || exec sudo chattr "$how" -- "$@"
EOF

sudo chmod 755 /usr/bin/ditto /usr/bin/chflags /usr/bin/sips
sudo mkdir -p /usr/libexec
sudo ln -sfn /usr/lib/openssh/sftp-server /usr/libexec/sftp-server
