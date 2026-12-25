# 全链路检查的一段：从 HiGitHub 导入（GitHub这条线第 06 张）。跑检查.sh 拼进来跑（source），接在 GitHub项目 后面（用它存下的 e2e-lamp、$project_page）。
# 编一份导出（字段照 HiGitHub「备份与导出」下载的那一份）放进外框选文件时回的地方，在设置「高级」里照用户的点法走一遍。
# 看：选文件 → 弹窗里的数对 → 开始 → 导完；墙上先后照点星的时间，介绍、封面都在，点开写着说明书在下载；侧栏底部写还剩几个；内容.md 里有介绍。
# 检查里不连网，说明书取不到，停着等。再给搬来的那个换封面：默认的、搬来的、自己选的一张来回换（第 09 张）。看完回到 X，后面几段照旧。每个 ✓ 后面写着它防什么问题。
mkdir -p $work/备份盘
python3 - "$work/备份盘/higithub-export.json" "$work/备份盘/cover.png" <<'PY'
import base64, json, struct, sys, zlib

def png(width, height):
    rows = b"".join(b"\x00" + b"\x2f\x80\xed" * width for _ in range(height))
    def part(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    head = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + part(b"IHDR", head) + part(b"IDAT", zlib.compress(rows)) + part(b"IEND", b"")

def project(number, repository, name, starred):
    return {"id": number, "status": "active", "source": "stars", "collectedAt": starred, "starredAt": starred,
            "category": {"id": "desk", "name": "桌上的灯"},
            "organization": {"oneLine": f"{name} 的一句话", "detailedSummary": f"{name} 是一盏编出来的灯。", "capabilities": ["一句命令开灯"],
                             "scenarios": ["半夜写代码，不想起身"], "categoryId": "desk", "usageTags": ["智能家居"], "techTags": ["Swift"],
                             "usage": {"forms": ["命令行"], "selfHost": False, "needsKey": True}, "aliases": ["台灯遥控器"]},
            "repository": {"id": repository, "owner": "made-up-author", "name": name, "fullName": f"made-up-author/{name}",
                           "canonicalUrl": f"https://github.com/made-up-author/{name}", "ownerAvatarUrl": None, "description": "A made-up lamp",
                           "topics": ["lamp"], "primaryLanguage": "Swift", "license": None, "stars": 1200, "archived": False}}

cover = "data:image/png;base64," + base64.b64encode(png(640, 320)).decode()
json.dump({"formatVersion": 1, "exportedAt": "2026-12-20T01:00:00.000Z",
           "categories": [{"id": "desk", "name": "桌上的灯", "parentId": None, "enabled": True, "note": "放在桌上的"}],
           "collections": [project(1, 900100777, "e2e-lamp", "2026-11-01T01:00:00.000Z"),
                           project(2, 900100778, "e2e-old-lamp", "2020-01-01T01:00:00.000Z"),
                           project(3, 900100779, "e2e-moved-lamp", "2099-01-01T01:00:00.000Z")],
           "covers": [{"collectionId": 3, "source": "ai", "image": cover}], "usageTags": [], "pendingTags": [], "importTasks": []},
          open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
# 换封面时自己选的那张
open(sys.argv[2], "wb").write(png(2000, 1000))
PY
moved_row="document.querySelector('[data-group=\"从 HiGitHub 导入\"] [data-row=导入]')"
ev "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'Comma', key: '≤', metaKey: true, altKey: true, bubbles: true, cancelable: true })); true" \
  >/dev/null
expect "按 ⌥⌘,：「高级」里有「从 HiGitHub 导入」（检查自己的准备）" "$moved_row?.querySelector('.set-label')?.textContent === '导入 HiGitHub 中的项目'"
ev "$moved_row.querySelector('button').click(); true" >/dev/null
expect "选了导出文件：弹窗里写新增 2 个、已有 1 个、新建一个分类（防：后台回的和窗口要的对不上，弹不出来）" \
  "['新增2 个项目', '已有1 个，仅补充缺少的内容', '中文介绍3 个', '封面1 张', '分类1 个新建'].every((one) => \
  [...document.querySelectorAll('.sheet .facts-row')].some((row) => row.textContent === one)) \
  || document.querySelector('.sheet')?.innerText || $moved_row.innerText"
ev "document.querySelector('.sheet [data-act=start]').click(); true" >/dev/null
expect "点「开始导入」：导完了，写添了几个" "$moved_row.querySelector('.set-label').textContent === '导入完成' \
  && $moved_row.querySelector('.set-desc').textContent.startsWith('已添加 2 个，1 个已在 himind 中') || $moved_row.innerText"
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "回到列表（检查自己的准备）" "!document.querySelector('.settings') && !!document.querySelector('.sb-nav [data-source=github]')"
ev "document.querySelector('.sb-nav [data-source=github]').click(); true" >/dev/null
expect "墙上三个，先后照点星的时间；搬来的写介绍里那句话、用搬来的封面（防：都挤在今天，封面全是星图）" "(() => { \
  const cards = [...document.querySelectorAll('.project-home .note-card')], first = cards[0], text = (sel) => first?.querySelector(sel)?.textContent; \
  const names = cards.map((one) => one.querySelector('.project-name').textContent).join(); \
  return names === 'e2e-moved-lamp,e2e-lamp,e2e-old-lamp' && text('.project-line') === 'e2e-moved-lamp 的一句话' \
  && first.querySelector('.card-img img')?.getAttribute('src').startsWith('himind://') && !first.querySelector('[data-star-chart]'); })() \
  || document.querySelector('.project-home')?.innerText"
expect "侧栏底部写着说明书还剩 2 个（防：导完了点开没有说明书，不知道还在下）" \
  "/说明书.*，还剩 2 个$/.test(document.querySelector('.sb-task [data-task=moving]')?.textContent ?? '')"
ev "document.querySelector('.project-home .note-card').click(); true" >/dev/null
expect "点开：介绍几块都在，底下写着说明书在下载" "$project_page?.querySelector('.project-detail-name')?.textContent === 'e2e-moved-lamp' \
  && $project_page.querySelector('.project-intro')?.innerText.includes('半夜写代码，不想起身') \
  && $project_page.querySelector('.project-detail-failed')?.textContent === '正在下载说明书，完成后显示在此处' || $project_page?.innerText"
moved_file=$(grep -rlF 'e2e-moved-lamp 是一盏编出来的灯' $library/收藏/GitHub --include=内容.md | head -1)
[[ -n $moved_file ]] || { print -r -- "✗ 收藏/GitHub 里没有带介绍的 内容.md"; exit 1; }
print -r -- "✓ 内容.md 里也有介绍（防：给 AI 读的那份缺一截）"

# —— 换封面（第 09 张）：从搬来的换成默认的（这个项目自己没有封面，是星图），再换成自己选的一张
cover_cells="[...document.querySelectorAll('.panel:not([data-leaving]) .cover-choice')]"
cover_says="$cover_cells.map((one) => one.innerText.trim() + (one.getAttribute('aria-pressed') === 'true' ? '*' : '')).join('|')"
wall_cover="document.querySelector('.project-home .note-card .picture')"
wall_file="$wall_cover.querySelector('img:last-of-type')?.src.startsWith('himind://files/thumb/')"
ev "$project_page.querySelector('.cover-act').click(); true" >/dev/null
expect "点「更换封面」：默认的、从 HiGitHub 搬来的两张，圈着搬来的那张" "$cover_says === '默认封面|HiGitHub 封面*|选择图片' || $cover_says"
ev "${cover_cells}[0].click(); true" >/dev/null
expect "换成默认封面：墙上变成星图" "$cover_says === '默认封面*|HiGitHub 封面|选择图片' && 'starChart' in $wall_cover.dataset || $cover_says"
ev "${cover_cells}[1].click(); true" >/dev/null
expect "换回搬来的那张：墙上又是它（防：换走就删了，换不回来）" "$cover_says === '默认封面|HiGitHub 封面*|选择图片' && $wall_file || $cover_says"
ev "window.__moved = [...$wall_cover.querySelectorAll('img')].at(-1).src; ${cover_cells}[2].click(); true" >/dev/null
expect "自己选一张：墙上换成它，按钮变回「更换封面」" "$project_page.querySelector('.cover-act').textContent === '更换封面' && $wall_file \
  && [...$wall_cover.querySelectorAll('img')].at(-1).src !== window.__moved \
  && !document.querySelector('.panel:not([data-leaving])') || document.querySelector('.toast')?.innerText"
expect "再点开：多了一格「自选」、圈着它，小图读得出来" "(() => { if (!$cover_cells.length) $project_page.querySelector('.cover-act').click(); \
  const own = ${cover_cells}[2]; return /^自选 · /.test(own?.innerText.trim()) && own.getAttribute('aria-pressed') === 'true' \
  && own.querySelector('img')?.naturalWidth === 1440; })() \
  || $cover_says"
own_cover=$(find "$(dirname $moved_file)/.封面" -name 'own-*' | head -1)
[[ -s $own_cover ]] || { print -r -- "✗ 收藏文件夹里没有留下自己选的那张封面"; exit 1; }
print -r -- "✓ 选的那张在收藏文件夹里留了一份（防：原来的图挪走了，封面就没了）"
ev "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'Escape', key: 'Escape', bubbles: true, cancelable: true })); true" >/dev/null
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X：列表还是那些推文" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('.project-home')"
