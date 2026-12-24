# 全链路检查的一段：重做 GitHub 项目的封面（GitHub这条线第 09 张）。跑检查.sh 拼进来跑（source），接在 项目介绍 后面，
# 用它存的 e2e-switch 那个项目（没有封面，画的是星图）、开着的假 AI 服务（$ai_port，画出来一张纯蓝的）和 ev、expect、$work、$agent_port。
# 加一个图片生成模型 → 点开项目点「重做封面」→ 点开的、墙上的都换成画出来的 → 假服务只收到一单。每个 ✓ 后面写着它防什么问题。
draw_added=$(curl -s -o $work/加画图模型.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' \
  --data "{\"name\": \"画封面\", \"url\": \"http://127.0.0.1:$ai_port/v1\", \"model\": \"fake-draw\", \"key\": \"sk-e2e-draw\", \"image\": {\"price\": 0.24}}" \
  "http://127.0.0.1:$agent_port/v1/ai/models")
[[ $draw_added == 200 ]] || { print -r -- "✗ 加图片生成模型没加上（$draw_added）：$(cat $work/加画图模型.txt)"; exit 1; }
ev "document.querySelector('.sb-nav [data-source=github]').click(); true" >/dev/null
expect "到 GitHub 那面墙，画着星图（检查自己的准备）" "!!document.querySelector('.project-list .note-card [data-star-chart]')"
ev "document.querySelector('.project-list .note-card').click(); true" >/dev/null
draw_page="document.querySelector('.detail-pane .detail-body:not(.detail-ghost)')"
draw_button="$draw_page?.querySelector('.cover-act[data-act=redraw]')"
expect "点开：「重做封面」写着价钱，加好的模型直接用上了（防：加了模型还说没有）" \
  "$draw_button?.textContent === '重做封面 · 约 0.24 元' || $draw_page?.querySelector('.project-detail-cover')?.textContent"
ev "const button = $draw_button; button.click(); button.click(); true" >/dev/null
expect "画好自己换上：点开的、墙上的都不再是星图" "!$draw_page.querySelector('.project-detail-cover [data-star-chart]') \
  && !document.querySelector('.project-list .note-card [data-star-chart]') && $draw_page.querySelector('.project-detail-cover img')?.naturalWidth > 0 \
  || $draw_page.querySelector('.project-detail-cover').textContent"
python3 - "$work/AI.log" <<'PY' || exit 1
import json, sys
from pathlib import Path
asked = [json.loads(line) for line in Path(sys.argv[1]).read_text().splitlines()]
drawn = [one["prompt"] for one in asked if one["model"] == "fake-draw"]
if len(drawn) != 1:
    sys.exit(f"✗ 连点两下下了 {len(drawn)} 单")
if "项目名称：e2e-switch\n" not in drawn[0] or "{" in drawn[0]:
    sys.exit(f"✗ 发出去的提示词不对：{drawn[0][:200]}")
PY
print -r -- "✓ 只下了一单，说的是这个项目的名字和介绍（防：连点两下花两份钱；空没换掉就发出去）"
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X：列表还是那些推文" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('.project-list')"
