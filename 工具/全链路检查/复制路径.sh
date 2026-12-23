# 全链路检查的一段（第 17 张工单）：点「复制路径给 AI」，剪贴板里是那一条 内容.md 的完整路径，文件真的在临时资料库里。
# 检查版放进它自己那块剪贴板（名字是它的应用编号），用户的剪贴板不动（只看它变没变过，不读里面的东西）。
# 跑检查.sh 拼进来跑（source），用它的 ev、expect、pasteboard、$copy_button、$rows、$author、$library、$bundle_id。
user_changes() { pasteboard "\$.NSPasteboard.generalPasteboard.changeCount"; }
handle=$(ev "($author)(${rows}[0]).slice(1)" | tr -d '"')
ev "${rows}[0].click(); true" >/dev/null
expect "打开最上面那条，详情里有「复制路径给 AI」" "document.querySelector('.tweet-detail-author')?.textContent === '@$handle' && !!$copy_button"
# 点一下「复制路径给 AI」，等检查版自己那块剪贴板里出现路径（先清空，第二回点也看得出写没写）
copy_path() {
  pasteboard "\$.NSPasteboard.pasteboardWithName('$bundle_id').clearContents" >/dev/null
  ev "$copy_button.click(); true" >/dev/null
  copied=""
  for _ in {1..50}; do
    copied=$(pasteboard "const s = ObjC.unwrap(\$.NSPasteboard.pasteboardWithName('$bundle_id').stringForType(\$.NSPasteboardTypeString));
      s === undefined ? '' : s")
    [[ -n $copied ]] && break
    sleep 0.1
  done
}
clip_before=$(user_changes)
copy_path
if [[ $copied == $library/*/内容.md && -f $copied ]] && grep -q -- "$handle" $copied; then
  print -r -- "✓ 点详情里的「复制路径给 AI」：剪贴板里是那一条 内容.md 的完整路径，文件真的在资料库里、写的是那一条（防：路径是编的、相对的，AI 打不开）"
else
  print -r -- "✗ 复制路径给 AI：剪贴板里是「$copied」，要的是 $library 里 @$handle 那一条的 内容.md"; exit 1
fi
# 用户的剪贴板只看它变没变过（改动次数），不读里面的东西。本机跑时用户正好在那一两秒拷了东西也会变（待定第 172 张）：
# 变了就再点一回、再看一回，还变才算检查动的（用户两回都正好赶上那一两秒的可能小到不算）
if [[ $(user_changes) != $clip_before ]]; then
  clip_before=$(user_changes)
  copy_path
  [[ $(user_changes) == $clip_before ]] || { print -r -- "✗ 检查动了用户的剪贴板（点了两回都变了）"; exit 1; }
  print -r -- "  点第一回时用户的剪贴板变过，再点一回没变：是这会儿有人拷了东西，不算检查动的"
fi
print -r -- "✓ 用户的剪贴板没动过（防：跑一遍检查，用户刚拷的东西被冲掉）"
expect "提示条：已复制文件路径" "[...document.querySelectorAll('.toast-message')].some((one) => one.textContent === '已复制文件路径，可粘贴给 AI 读取')"
