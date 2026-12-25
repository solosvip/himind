# 全链路检查的一段：AI 写 GitHub 项目的中文介绍（GitHub这条线第 08 张）。跑检查.sh 拼进来跑（source），接在 AI模型、知识库 后面，
# 用它们留下的 $model_id（指着本机的假 AI 服务，怎么答在 假项目介绍.py）和 ev、expect、$work、$library、$agent_port。
# 选好模型 → 存一个编的项目 → 点开自己有了介绍、放进了一个分类 → 内容.md 里也有。每个 ✓ 后面写着它防什么问题。
intro_chosen=$(curl -s -o $work/选介绍模型.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' \
  --data "{\"feature\": \"projectIntro\", \"model\": \"$model_id\"}" "http://127.0.0.1:$agent_port/v1/ai/uses")
[[ $intro_chosen == 200 ]] || { print -r -- "✗ 给「GitHub 项目介绍」选模型没选上（$intro_chosen）：$(cat $work/选介绍模型.txt)"; exit 1; }
intro_saved=$(python3 <<'PY' \
  | curl -s -o $work/存-要介绍的项目.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data-binary @- "http://127.0.0.1:$agent_port/v1/collect"
import json
url = "https://github.com/made-up-author/e2e-switch"
readme = '<article xmlns="http://www.w3.org/1999/xhtml" class="markdown-body"><p>Turn a made-up lamp on and off.</p></article>'
raw = {"id": "900100901", "owner": "made-up-author", "owner_id": "7001", "name": "e2e-switch", "description": "A made-up lamp switch",
       "topics": ["lamp"], "language": "Swift", "license": "MIT", "stars": 12, "forks": 0, "archived": False, "fork": False, "readme": readme}
print(json.dumps({"version": 2, "source": "github", "action": "save", "page_url": url, "root": {"kind": "project", "id": raw["id"], "url": url},
                  "raw": raw, "captured_at": "2026-12-21T01:00:00Z"}, ensure_ascii=False))
PY
)
[[ $intro_saved == 200 ]] || { print -r -- "✗ 经本地接口存 GitHub 项目没存上（$intro_saved）：$(cat $work/存-要介绍的项目.txt)"; exit 1; }
expect "存了一个项目：左边有「GitHub」（检查自己的准备）" "!!document.querySelector('.sb-nav [data-source=github]')"
ev "document.querySelector('.sb-nav [data-source=github]').click(); true" >/dev/null
expect "墙上那一张自己换成了介绍里的一句话（防：写好了墙上还是外文）" \
  "document.querySelector('.project-home .project-line')?.textContent === 'e2e-switch 用一句命令开关桌上的台灯' || document.querySelector('.project-home')?.innerText"
ev "document.querySelector('.project-home .note-card').click(); true" >/dev/null
intro_page="document.querySelector('.detail-pane .detail-body:not(.detail-ghost)')"
expect "点开：几块介绍都在，没有「正在生成」（防：后台回的和窗口要的对不上）" "$intro_page?.querySelector('.project-intro')?.innerText.includes('离开桌子时一起关掉') \
  && $intro_page.querySelector('.project-intro')?.innerText.includes('台灯遥控器') && !$intro_page.querySelector('.project-intro-note') || $intro_page?.innerText"
expect "同一回里放进了它挑的分类" "$intro_page?.querySelector('.info-bar')?.textContent.includes('开发与编程') || $intro_page?.querySelector('.info-bar')?.innerText"
intro_file=$(grep -rlF '台灯遥控器' $library/收藏/GitHub --include=内容.md | head -1)
[[ -n $intro_file ]] || { print -r -- "✗ 收藏/GitHub 里没有带介绍的 内容.md"; exit 1; }
print -r -- "✓ 内容.md 里也有介绍（防：给 AI 读的那份缺一截）"
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X：列表还是那些推文" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('.project-home')"
