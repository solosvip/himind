# 全链路检查的一段（「原版」这一串最后面）：等 导出.sh 里那个后台浏览器看完，看它过没过。跑检查.sh 拼进来跑（source）。
wait $export_pid && code=0 || code=$?
export_pid=""
(( code == 0 )) || { cat $work/导出打得开没.txt; exit 1; }
print -r -- "✓ 浏览器直接打开导出的 HTML（不要 himind）：标题、作者、样式都在，原图显示出来，动图指着旁边的 图片/2.mp4、自己循环放（防：HTML 指着资料库、himind:// 的地址，离开 himind 就是一堆破图）"
rm -rf -- $exported
