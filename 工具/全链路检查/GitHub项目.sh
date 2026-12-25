# 全链路检查的一段：收一个 GitHub 项目（GitHub这条线第 04 张）。跑检查.sh 拼进来跑（source），接在网页后面，用它的 ev、check、expect、$work、$agent_port。
# 照插件的样子经本地接口存一个编的项目（字段照 浏览器插件/平台/GitHub/项目.js 交来的那一份），图是本机那个图片服务里的。
# 看：左边出现「GitHub」→ 墙上一张 → 点开 → 资料和说明书都在，页内跳转留着，图都是本机的（断网也看得到）→ 内容.md 里也有说明书。
# 看完回到 X，后面几段照旧。每个 ✓ 后面写着它防什么问题。
project_url="https://github.com/made-up-author/e2e-lamp"
# 开头那一段把「下载媒体」只勾了 X，这里连 GitHub 勾上，看完换回去：后面「关掉下载」那一段照只勾着 X 查
github_images() {
  curl -s -f -o /dev/null -X PUT -H 'Content-Type: application/json' --data "{\"media_download\":{\"enabled\":true,\"images\":$1,\"videos\":[\"x\"]}}" \
    "http://127.0.0.1:$agent_port/v1/settings" || { print -r -- "✗ 没能改「下载媒体」勾着哪几个"; exit 1; }
}
github_images '["x","github"]'
print -r -- '<svg xmlns="http://www.w3.org/2000/svg" width="320" height="90"><rect width="320" height="90"/></svg>' > $work/图/示意图.svg
project_saved=$(python3 - "$project_url" "http://127.0.0.1:$media_port/示意图.svg" <<'PY' \
  | curl -s -o $work/存-项目.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data-binary @- "http://127.0.0.1:$agent_port/v1/collect"
import json, sys, urllib.parse
url = sys.argv[1]
drawing = urllib.parse.quote(sys.argv[2], safe=":/")

def head(level, title, name):
    return (f'<div class="markdown-heading"><h{level} class="heading-element">{title}</h{level}>'
            f'<a id="user-content-{name}" class="anchor" href="#{name}"><svg class="octicon"><path d="m7 3"/></svg></a></div>')

readme = ('<article xmlns="http://www.w3.org/1999/xhtml" class="markdown-body entry-content container-lg" itemprop="text">'
          + head(1, "全链路小台灯", "全链路小台灯") + '<p>先看<a href="#怎么装">怎么装</a>。</p>'
          + head(2, "怎么装", "怎么装") + '<pre>brew install e2e-lamp</pre><p>全链路检查的说明书。</p>'
          f'<p><img src="{drawing}"/></p></article>')
raw = {"id": "900100777", "owner": "made-up-author", "owner_id": "7001", "name": "e2e-lamp", "description": "全链路检查的一盏小台灯",
       "website": "https://lamp.example.com", "topics": ["lamp", "command-line"], "language": "Swift", "license": "MIT",
       "stars": 1234, "forks": 5, "archived": False, "fork": False, "readme": readme}
print(json.dumps({"version": 2, "source": "github", "action": "save", "page_url": url, "root": {"kind": "project", "id": raw["id"], "url": url},
                  "raw": raw, "captured_at": "2026-12-21T01:00:00Z"}, ensure_ascii=False))
PY
)
[[ $project_saved == 200 ]] || { print -r -- "✗ 经本地接口存 GitHub 项目没存上（$project_saved）：$(cat $work/存-项目.txt)"; exit 1; }
project_page="document.querySelector('.detail-pane .detail-body:not(.detail-ghost) .project-detail')"
expect "存了一个项目：左边出现「GitHub」（防：正式版里还藏着，存进去看不到）" "!!document.querySelector('.sb-nav [data-source=github]')"
ev "document.querySelector('.sb-nav [data-source=github]').click(); true" >/dev/null
expect "点「GitHub」：墙上一张，名字、那句话、语言、星数都对，没封面的画了星图" \
  "document.querySelectorAll('.project-home .note-card').length === 1 && document.querySelector('.project-home .project-name')?.textContent === 'e2e-lamp' \
  && document.querySelector('.project-home .project-line')?.textContent === '全链路检查的一盏小台灯' \
  && document.querySelector('.project-home .home-meta')?.textContent.includes('Swift') && !!document.querySelector('.project-home [data-star-chart] img')"
ev "document.querySelector('.project-home .note-card').click(); true" >/dev/null
expect "点开：资料和说明书都在（防：后台回的和窗口要的对不上，右边空着）" \
  "$project_page?.querySelector('.project-detail-facts')?.innerText.replace(/\\s+/g, ' ').trim().endsWith('made-up-author 1,234 Swift MIT') \
  && [...$project_page.querySelectorAll('.project-detail-topics .tag')].map((one) => one.textContent).join() === 'lamp,command-line' \
  && $project_page.querySelector('.project-readme-title')?.textContent === '全链路小台灯' \
  && $project_page.querySelector('.project-readme .md-body h2')?.textContent === '怎么装' \
  && $project_page.querySelector('.project-readme pre')?.textContent === 'brew install e2e-lamp' || $project_page?.innerText"
expect "说明书里指到自己一节的链接还在，点了留在 himind 里（防：打开浏览器去 GitHub）" "(() => { \
  const link = [...$project_page.querySelectorAll('.project-readme .md-link')].find((one) => one.textContent === '怎么装'); link?.click(); return !!link; })()"
ev "$project_page.querySelector('.project-readme .md-img')?.scrollIntoView(); true" >/dev/null
expect "说明书里的 SVG 存到了本机，窗口画得出来，还是原来那么宽（防：存下来的显示成裂图）" "(() => { \
  const img = $project_page.querySelector('.project-readme .md-img'); \
  return /^himind:.*\\/1\\.svg/.test(img?.getAttribute('src') ?? '') && img.complete && img.naturalWidth === 320 || img?.outerHTML; })()"
github_images '["x"]'
check "这一栏里的图没有一张要上网取（防：断网点开只剩空框）" \
  "[...$project_page.querySelectorAll('img')].every((one) => !/^https?:/.test(one.getAttribute('src') ?? ''))"
project_file=$(grep -rlF '全链路检查的说明书' $library/收藏/GitHub --include=内容.md | head -1)
[[ -n $project_file ]] || { print -r -- "✗ 收藏/GitHub 里没有带说明书的 内容.md"; exit 1; }
print -r -- "✓ 内容.md 里也有说明书全文（防：给 AI 读的那份缺一截）"
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X：列表还是那些推文" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('.project-home')"
