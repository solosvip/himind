# 网页检查：从 HiGitHub 导入（browserCheck.sh 拼进来跑，GitHub这条线第 06 张；用 lib/settingsPage.zsh 的 open_settings_page 开页、它装的 $T）。
# 1 设置「高级」里那一组：选文件 → 弹窗里说清几个新的、几个已有、分类怎么对 → 开始 → 进度 → 导完；选错了、点了取消什么都不动；
# 2 说明书：设置里那一行（「高级」，没下完时「GitHub 星标」那一页也有）和侧栏底部那一行一起变，能暂停、继续；点开一个还没有说明书的，写着在下载，下好了自己换上。
# 假后台的导入记在内存里（fakeHiGitHub.ts）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_settings_page
H="window.__fakeShell.higithub"
moved() { print -r -- "($T.group('从 HiGitHub 导入')?.querySelector('[data-row=\"$1\"]') ?? null)"; }
import_row=$(moved 导入)
import_line="($import_row?.querySelector('.set-desc')?.textContent ?? '')"
import_label="($import_row?.querySelector('.set-label')?.textContent ?? '')"
pick="[...($import_row?.querySelectorAll('button') ?? [])].find((one) => one.textContent === '选择文件')"
sheet="document.querySelector('.sheet')"
fact() {
  print -r -- "[...$sheet.querySelectorAll('.facts-row')].find((one) => one.querySelector('dt').textContent === '$1')?.querySelector('dd').textContent"
}
import_starts="$T.sent('request').filter((m) => m.path === '/v1/import/higithub/start')"
enter_settings 收集
ab eval "$T.key('Comma', '≤', { altKey: true })" >/dev/null

if section 1 设置里导入; then
expect "「高级」里有「从 HiGitHub 导入」：说先去哪下载、再选哪个文件" \
  "$T.title() === '高级' && $import_label === '导入 HiGitHub 中的项目' \
  && $import_line === '先在 HiGitHub 的「备份与导出」中下载完整导出，再选择下载的文件' && !$pick.disabled"
check "说明写着不使用 AI、说明书另外下载、所选文件不动（防：以为又要花一遍钱，怕原来的文件被改）" "(() => { \
  const note = $T.group('从 HiGitHub 导入').querySelector('.set-info').getAttribute('aria-label'); \
  return ['不使用 AI', '逐个从 GitHub 下载', '不会修改或移动'].every((one) => note.includes(one)); })()"
ab eval "$H.pick = null; $pick.click()" >/dev/null
expect "在面板里点了取消：什么都不出（防：取消了还弹窗、开始导）" \
  "$T.sent('pick').at(-1)?.what === 'higithub-export' && !$pick.disabled && !$sheet && $import_starts.length === 0"
ab eval "Object.assign($H, { pick: '/Users/me/Downloads/other.json', reject: '这不是 HiGitHub 的导出文件' }); $pick.click()" >/dev/null
expect "选错了文件：那一行换成红字写哪里不对，不弹窗（防：选错了不知道哪里错，或者导进来一堆乱的）" \
  "$import_line === '这不是 HiGitHub 的导出文件' && !!$import_row.querySelector('[data-tone=error][role=alert]') && !$sheet && $import_starts.length === 0"
ab eval "Object.assign($H, { pick: '/Users/me/Downloads/higithub-export.json', reject: null }); $pick.click()" >/dev/null
expect "选对了：弹窗说清几个新的、几个已有、介绍和封面几个、分类怎么对（防：不问一声就进来几百个）" \
  "!!$sheet && $(fact 新增) === '345 个项目' && $(fact 已有) === '12 个，仅补充缺少的内容' && $(fact 中文介绍) === '355 个' \
  && $(fact 封面) === '340 张' && $(fact 分类) === '11 个已有，1 个新建' && $sheet.querySelector('.facts-item dt').textContent === '台灯与照明'"
check "红字收起来了，还没有开始导" "!$import_row.querySelector('[data-tone=error]') && $import_starts.length === 0 && $H.phase === 'idle'"
archived="$sheet.querySelector('[role=checkbox]')"
check "归档的默认不导，勾和要点块里的字左边对齐" "$archived.getAttribute('aria-checked') === 'false' && $archived.textContent === '同时导入在 HiGitHub 中已归档的 8 个项目' \
  && Math.abs($T.box($archived.firstElementChild).left - $T.box($sheet.querySelector('.facts dt')).left) < 0.5"
ab eval "$archived.click()" >/dev/null
expect "勾上：几行数跟着加" "$archived.getAttribute('aria-checked') === 'true' && $(fact 新增) === '353 个项目' && $(fact 封面) === '342 张'"
ab eval "$archived.click()" >/dev/null
expect "去掉勾：数回来" "$(fact 新增) === '345 个项目'"
ab eval "$pace.hold('importHiGitHub'); $pace.hold('readmes'); $sheet.querySelector('[data-act=start]').click()" >/dev/null
expect "点「开始导入」：弹窗收起，写导到第几个、有进度圈，没有再选文件的按钮（防：导到一半又开一回）" \
  "!$sheet && $import_label === '正在导入：0 / 357 个项目' && !!$import_row.querySelector('[role=progressbar]') && !($pick)"
check "送去后台的是选的那个文件、不带归档的（防：看的是一份、导的是另一份）" \
  "$import_starts.length === 1 && ${import_starts}[0].body === JSON.stringify({ path: '/Users/me/Downloads/higithub-export.json', archived: false })"
ab eval "$pace.step('importHiGitHub')" >/dev/null
expect "导着：写添了几个、几个本来就有" "$import_label === '正在导入：100 / 357 个项目' && $import_line === '已添加 88 个，12 个已在 himind 中；导入期间可正常使用'"
ab eval "$pace.release('importHiGitHub')" >/dev/null
expect "导完了：绿勾，写添了几个；又能选文件" "$import_label === '导入完成' && $import_line.startsWith('已添加 345 个，12 个已在 himind 中') \
  && $import_row.querySelector('.status-mark')?.dataset.state === 'done' && !!($pick)"
ab eval "Object.assign($H, { phase: 'failed', message: '找不到所选文件' })" >/dev/null
expect "停住了：红字写为什么、怎么接着（防：停在一半不知道要做什么）" \
  "$import_label === '导入中断' && $import_line === '找不到所选文件。重新选择同一文件将从中断处继续' && !!$import_row.querySelector('[data-tone=error]')"
enter_entrance 'GitHub 星标'
expect "没导成的，「GitHub 星标」那一页也写着（防：离开「高级」就不知道停住了）" "$T.title() === 'GitHub 星标' && $import_label === '导入中断'"
ab eval "Object.assign($H, { phase: 'done', message: null, left: 0, missing: 0 })" >/dev/null
to_tab 高级
enter_entrance 'GitHub 星标'
expect "没有要看的了：那一页不再有这一组（防：平常摆在每个人的设置里）" "!!$T.group('GitHub 星标') && !$T.group('从 HiGitHub 导入')"
no_page_errors "从 HiGitHub 导入：设置里导入"
fi

if section 2 说明书; then
readme_row=$(moved 说明书)
readme_label="($readme_row?.querySelector('.set-label')?.textContent ?? '')"
online_again="window.__fakeShell.setOnline(false); window.__fakeShell.setOnline(true)"
done_now="phase: 'done', total: 357, done: 357, added: 345, had: 12, message: null"
to_tab 收集
ab eval "$pace.hold('readmes'); Object.assign($H, { $done_now, left: 118, missing: 3 })" >/dev/null
to_tab 高级
expect "还剩几个写在那一组里，下载不了的另起一行、能重试" \
  "$readme_label === '正在下载说明书，还剩 118 个' && $(moved 无法下载)?.querySelector('.set-label').textContent === '3 个项目的说明书无法下载'"
check "三行的字左边对齐（防：有标记的缩进去、没有的没缩，参差不齐）" "(() => { \
  const lefts = [...$T.group('从 HiGitHub 导入').querySelectorAll('.set-label')].map((one) => $T.box(one).left); \
  return lefts.length === 3 && lefts.every((one) => Math.abs(one - lefts[0]) < 0.25); })()"
ab eval "$(moved 无法下载).querySelector('button').click()" >/dev/null
expect "点「重试」：算回还没下的里，那一行收起来" "$readme_label === '正在下载说明书，还剩 121 个' && !$(moved 无法下载)"
ab eval "Object.assign($H, { held: 'GitHub 限制了访问频率', until: new Date(new Date().setHours(23, 58, 0, 0)).toISOString() })" >/dev/null
expect "停着等的时候写为什么、几点接着，不是红字（防：半天不动，以为坏了）" "$readme_label === '说明书等待下载，还剩 121 个' \
  && $readme_row.querySelector('.set-desc').textContent === 'GitHub 限制了访问频率，23:58 自动继续' && !$readme_row.querySelector('[data-tone=error]')"
ab eval "$readme_row.querySelector('button').click()" >/dev/null
expect "点「暂停」：写已暂停，按钮换成「继续」" "$H.paused === true && $readme_label === '说明书下载已暂停，还剩 121 个' && $readme_row.querySelector('button').textContent === '继续'"

# —— 出了设置：侧栏底部那一行、点开一个还没有说明书的
open_shell "?sources=all&projects=48"
task="document.querySelector('.sb-task [data-task=moving]')"
ab eval "$pace.hold('readmes'); Object.assign($H, { $done_now, left: 118 }); $online_again" >/dev/null
expect "侧栏底部写着还剩几个（防：导完了墙上点开没有说明书，不知道还在下）" "$task?.textContent === '正在下载说明书，还剩 118 个'"
ab eval "document.querySelector('.sb-task').click()" >/dev/null
expect "点它：能暂停、能去设置" "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].map((one) => one.textContent).join() === '暂停下载,GitHub 星标设置'"
ab eval "document.querySelector('.menu:not([data-leaving]) .menu-item').click()" >/dev/null
expect "暂停了：那一行还在，写已暂停" "$H.paused === true && $task?.textContent === '说明书下载已暂停，还剩 118 个'"
ab eval "document.querySelector('.sb-task').click()" >/dev/null
expect "再点它：第一项换成「继续下载」" "document.querySelector('.menu:not([data-leaving]) .menu-item')?.textContent === '继续下载'"
ab eval "document.querySelector('.menu:not([data-leaving]) .menu-item').click()" >/dev/null
expect "接着下" "$H.paused === false && $task?.textContent === '正在下载说明书，还剩 118 个'"

detail() { print -r -- "$S.\$('.detail-pane .detail-body:not(.detail-ghost) $1')"; }
swap="((readme, text) => { const fake = window.__fakeShell, all = fake.articles; \
  const id = fake.items.find((one) => one.source === 'github' && one.lead === 'tidepool').id; \
  const was = all.get(id); all.set(id, { ...was, text, project: { ...was.project, readme } }); fake.mark([id], { read: true }); return true; })"
ab eval "$S.\$('.sb-nav [data-source=github]').click()" >/dev/null
ab eval "$swap({ problem: null }, null)" >/dev/null
expect "墙在（检查自己的准备）" "$S.\$\$('.project-list .note-card .project-name').some((one) => one.textContent === 'tidepool')"
ab eval "$S.\$\$('.project-list .note-card').find((one) => one.querySelector('.project-name').textContent === 'tidepool').click()" >/dev/null
expect "点开一个还没有说明书的：介绍照样看，底下写着正在下载（防：底下空着，以为它没有说明书）" \
  "$(detail .project-detail-name)?.textContent === 'tidepool' && !!$(detail .project-intro) \
  && $(detail .project-detail-failed)?.textContent === '正在下载说明书，完成后显示在此处'"
ab eval "$swap({ problem: '项目不存在，或已设为私密' }, null)" >/dev/null
expect "取不到的写为什么" "$(detail .project-detail-failed)?.textContent === '说明书无法下载：项目不存在，或已设为私密'"
ab eval "$swap(null, '# Tidepool\n\nA made-up readme.')" >/dev/null
expect "下好了：就地换成说明书，不用关了再点开" "!$(detail .project-detail-failed) && $(detail .project-readme)?.textContent.includes('A made-up readme.')"
ab eval "$pace.release('readmes')" >/dev/null
expect "都下完了：侧栏底部那一行收起来" "$H.left === 0 && !$task"
no_page_errors "从 HiGitHub 导入：说明书"
fi
