# 网页检查：X 的长列表（browserCheck.sh 拼进来跑，接在 shellPage.sh 后面、用 browserCheck.sh 里的 open_shell；第 1 段第 09 张工单第二段）。
# 假外框加 ?many=10000：新原型的推文复制成 1 万条。看：只画看得见的几十行；滚到这一段的底、顶，往那头接着装 1000 条、另一头卸掉，
# 回话到的那一下眼前那条不动、不露白；回话还没到时人又滚回另一头，回话到了也不卸掉眼前那几条；开着详情的那条滑出这一段也留着；换页回来摆回看到的地方；窗口变宽变窄眼前那条不动；
# 新存一条：停在最顶上时出现在最上面，滚在下面时眼前那条不动；滚到整张列表的最底停得住、最后一条整条露出来。每个 ✓ 后面写着它防什么问题。
# 快速滚动每帧多久、10 万条在 listScale.sh，真后台的速度在「后台规模」（第 09 张工单第五段）。
ab set viewport 1280 800 >/dev/null
open_shell "?many=10000"
sc="$S.listScroller()"
# 和眼前那一行有关的检查没过时，印出当时的样子：之前和现在的眼前那一行、滚动区多宽、滚到哪（最多能滚到哪）、行间的缝、
# 画着的是第几到第几条、头一行和末一行在屏幕上的上下沿、眼前那条线在哪、上下垫了多高的空白、最近逐帧记的眼前那一行（去重后）
eye_report() { print -r -- "  当时：$(ab eval "(() => { const sc = $S.listScroller(); const r = $S.rows(); const edge = (el) => el && [Math.round(el.getBoundingClientRect().top), Math.round(el.getBoundingClientRect().bottom)]; const pad = sc.querySelector('.long-list')?.children; return JSON.stringify({ before: window.__before?.eye, now: $S.eye(), width: sc.clientWidth, top: sc.scrollTop, max: sc.scrollHeight - sc.clientHeight, gaps: $S.gaps(), rows: r.length, drawn: [r[0]?.getAttribute('aria-posinset'), r.at(-1)?.getAttribute('aria-posinset')], edges: [edge(r[0]), edge(r.at(-1))], line: Math.round(sc.getBoundingClientRect().top + $S.px('scroll-padding-top', sc)), pads: [pad?.[1]?.style.height, pad?.[3]?.style.height], frames: [...new Set($S.eyeFrames())].slice(0, 12) }); })()" 2>&1)"; }
expect "1 万条的列表画出来了" "$S.rows().length > 0"
check "1 万条只画看得见的几十行（上下多画一截，滚快了不露白）" "$S.rows().length > 2 && $S.rows().length < 80"
check "每一行写着排第几、一共几条（读屏念「第几条，共几条」）：第一条排第 1，一共 1 万条" "$S.rows()[0].getAttribute('aria-posinset') === '1' && $S.rows().every((row) => row.getAttribute('aria-setsize') === '10000')"
check "开起来只要最新的一段 3000 条，不一次要 1 万条" "$S.pages().join() === '/v1/items?source=x&limit=3000'"
check "画着的几行一行接一行：没有缝、不叠（量出来的高和上面垫的空白对得上）" "$S.gaps().length === 0"
check "滚动的高度是整段 3000 条的高，不是只有画着的几十行那么高" "$sc.scrollHeight > 3000 * 60"

# 开着第 2 条的详情，后面看它滑出这一段时留不留得住
ab eval "$S.rows()[1].click()" >/dev/null
expect "点第 2 条：详情打开" "$S.detail() === 'split' && $S.\$('.tweet-detail-author')?.textContent === $S.rows()[1].querySelector('.item-row-name').title"
ab eval "window.__held = { id: $S.rows()[1].dataset.itemId, author: $S.\$('.tweet-detail-author').textContent, text: $S.\$('.tweet-detail-text').textContent }" >/dev/null

# 滚到装着的这一段正中（约第 1500 条）：离两头都远，不该接着装；行高照估的算，不写死像素
ab eval "$sc.scrollTop = $sc.scrollHeight / 2" >/dev/null
expect "滚到中间：画出那里的几行，前后接得上" "($S.eye()?.pos ?? 0) > 1000 && $S.gaps().length === 0" || { eye_report; false; }
check "滚到中间还在装着的这一段里：不多要" "$S.pages().length === 1"

# —— 往下接着装的回话还压着，人又滚回了最上面：回话到了也不卸掉眼前那几条
ab eval "window.__fakeShell.pause(); $sc.scrollTop = $sc.scrollHeight" >/dev/null
expect "滚到这一段的底：往下接着要（回话先压着）" "$S.pages().length === 2"
ab eval "$sc.scrollTop = 0" >/dev/null
expect "回话还压着时滚回最上面" "$S.rows()[0]?.getAttribute('aria-posinset') === '1' && $sc.scrollTop === 0"
ab eval "window.__before = { eye: $S.eye() }; $S.watchEye(500); window.__fakeShell.resume()" >/dev/null
expect "放开回话" "$S.eyeFrames().done === true" || { eye_report; false; }
check "回话到了也不卸掉眼前那几条：最上面还是第 1 条，眼前那条一帧都没动（防：一到就卸掉上面 1000 条，画面跳走）" "$S.rows()[0]?.getAttribute('aria-posinset') === '1' && $S.sameEye($S.eye(), window.__before.eye) && new Set($S.eyeFrames()).size === 1" || { eye_report; false; }

# —— 滚到这一段的底：往下接着装。回话先压着，量好眼前那条再放
ab eval "window.__fakeShell.pause(); $sc.scrollTop = $sc.scrollHeight" >/dev/null
expect "滚到这一段的底：往下接着要 1000 条，接在第 3000 条后面" "$S.pages().at(-1) === '/v1/items?source=x&limit=1000&before=' + $S.idOf(3000)"
# 一下跳到这一段最底：眼前得画着一行。只空一瞬、马上画出来的不算毛病，下面接着装的几条从画好的样子量起；一直空着就是列表停在一行都没画的样子。
# 2026-11-18 PR #78 的 CI 撞过一回：量的时候一行都没画着，一直到放开回话才画出来，报成了下面「接着装的那一下画面不跳」。
# 本机连跑 70 回（一半让浏览器的 CPU 慢 6 倍）没复现，每回都是第 2997～3000 条、眼前第 2999 条（检查第 04 张）
expect "滚到这一段的底：画出了最后那几行，眼前有一行（防：一下跳到最底，列表一直空着）" "$S.eye() !== null" || { eye_report; false; }
ab eval "window.__before = { eye: $S.eye(), top: $sc.scrollTop }; $S.watchEye(500); window.__fakeShell.resume()" >/dev/null
expect "接着装好了：上面卸掉 1000 条，滚动的位置跟着往回挪了这 1000 条的高" "$S.eyeFrames().done === true && $sc.scrollTop < window.__before.top - 1000 * 60" || { eye_report; false; }
check "接着装的那一下画面不跳：眼前那条还在原来的位置（差不到 1 像素）" "$S.sameEye($S.eye(), window.__before.eye)" || { eye_report; false; }
check "接着装的那几帧里眼前那条一帧都没动（差不到 1 像素），也没有一帧是空白" "$S.steadyEye()" || { eye_report; false; }
check "接着装以后画着的几行照样接得上" "$S.gaps().length === 0"

ab eval "window.__fakeShell.pause(); $sc.scrollTop = $sc.scrollHeight" >/dev/null
expect "再滚到底：再往下接着要，接在第 4000 条后面" "$S.pages().at(-1) === '/v1/items?source=x&limit=1000&before=' + $S.idOf(4000)"
ab eval "window.__fakeShell.resume()" >/dev/null
expect "装好了：画着的是第 4000 条附近" "($S.eye()?.pos ?? 0) > 3900 && $S.gaps().length === 0" || { eye_report; false; }

# —— 开着详情的第 2 条已经滑出装着的这一段（现在是第 2001～5000 条）
check "开着详情的那条滑出这一段也留着：详情还开着，还是那一条" "$S.detail() === 'split' && $S.\$('.tweet-detail-author')?.textContent === window.__held.author && $S.\$('.tweet-detail-text')?.textContent === window.__held.text"
ab eval "window.__asked = $S.requests().length; window.__fakeShell.refresh(Number(window.__held.id), '开着的那条重新抓取后的全文')" >/dev/null
expect "开着的那条重新抓取了：详情换上新的全文" "$S.\$('.tweet-detail-text')?.textContent === '开着的那条重新抓取后的全文'"
check "只按编号再要它一条，不把整段 3000 条重要一遍" "$S.requests().length === window.__asked + 1 && $S.requests().at(-1) === '/v1/items/lookup?ids=' + window.__held.id"

# —— 滚回这一段的顶：往上接着装
ab eval "window.__fakeShell.pause(); $sc.scrollTop = 0" >/dev/null
expect "滚回这一段的顶：最上面是第 2001 条——前面 2000 条卸掉了，一次最多装 3000 条" "$S.rows()[0]?.getAttribute('aria-posinset') === '2001'"
expect "上面还有：往上接着要 1000 条，接在第 2001 条前面" "$S.pages().at(-1) === '/v1/items?source=x&limit=1000&after=' + $S.idOf(2001)"
ab eval "window.__before = { eye: $S.eye() }; $S.watchEye(500); window.__fakeShell.resume()" >/dev/null
expect "往上接着装好了：上面多出 1000 条" "$S.eyeFrames().done === true && $S.rows()[0].getAttribute('aria-posinset') !== '2001'" || { eye_report; false; }
check "往上接着装的那一下画面不跳：眼前那条还在原来的位置" "$S.sameEye($S.eye(), window.__before.eye)" || { eye_report; false; }
check "往上接着装的那几帧里眼前那条一帧都没动（差不到 1 像素），也没有一帧是空白" "$S.steadyEye()" || { eye_report; false; }

# —— 换页回来摆回看到的地方
# 滚到装着的这一段正中（约第 2500 条）：行高照估的算，不写死像素
ab eval "$sc.scrollTop = $sc.scrollHeight / 2" >/dev/null
expect "滚到别处" "($S.eye()?.pos ?? 0) > 2000" || { eye_report; false; }
sleep 0.3
ab eval "window.__before = { eye: $S.eye() }; $S.scopeRow('废纸篓').click()" >/dev/null
expect "去废纸篓" "$S.title() === '废纸篓'"
ab eval "$S.scopeRow('').click()" >/dev/null
expect "回到全部推文：还是离开时眼前那一条，在原来的位置" "$S.title() === '全部推文' && $S.sameEye($S.eye(), window.__before.eye)" || { eye_report; false; }
# 废纸篓是另一张列表（第 15 张工单起），回来要重装；不是列表的设置页，回来不重装
ab eval "window.__asked = $S.requests().filter((path) => path === '/v1/items?source=x&limit=3000').length; window.__before = { eye: $S.eye() }; $S.\$('[data-foot=settings]').click()" >/dev/null
expect "去设置" "!!$S.\$('.settings') && !!$S.\$('.sb [data-leave]')"
ab eval "$S.\$('.sb [data-leave]').click()" >/dev/null
expect "从设置回来：还是离开时眼前那一条，在原来的位置" "$S.title() === '全部推文' && $S.sameEye($S.eye(), window.__before.eye)" || { eye_report; false; }
check "从设置回来不重装列表（数据一直装着）" "$S.requests().filter((path) => path === '/v1/items?source=x&limit=3000').length === window.__asked"

# —— 窗口变宽变窄：文字重新折行，眼前那条不动
ab eval "window.__before = { eye: $S.eye() }" >/dev/null
ab eval "$S.watchEye(1500, 'resize')" >/dev/null
ab set viewport 1000 800 >/dev/null
expect "窗口拉窄到一次只显示一栏（详情盖上来）：眼前那条还在原来的位置" "$S.detail() === 'overlay' && $S.sameEye($S.eye(), window.__before.eye)" || { eye_report; false; }
ab eval "$S.press('Escape')" >/dev/null
expect "关上详情" "$S.detail() === 'none'"
ab eval "window.__before = { eye: $S.eye() }" >/dev/null
ab eval "$S.watchEye(1500, 'resize')" >/dev/null
ab set viewport 700 800 >/dev/null
expect "再拉窄到 700：文字折成更多行，眼前那条还在原来的位置，画着的几行照样接得上" "$S.listScroller().clientWidth < 500 && $S.sameEye($S.eye(), window.__before.eye) && $S.gaps().length === 0" || { eye_report; false; }
ab eval "$S.watchEye(1500, 'resize')" >/dev/null
ab set viewport 1280 800 >/dev/null
expect "拉回 1280：眼前那条还在原来的位置" "$S.listScroller().clientWidth > 900 && $S.sameEye($S.eye(), window.__before.eye) && $S.gaps().length === 0" || { eye_report; false; }
no_page_errors "长列表滚来滚去"

# —— 新存一条
open_shell "?many=10000"
expect "重新打开 1 万条的列表" "$S.rows().length > 0"
ab eval "window.__fakeShell.add({ authorHandle: 'top_new', lead: '停在最顶上时新存的' })" >/dev/null
expect "停在最顶上时新存一条：出现在最上面，一共多了一条" "$S.rows()[0]?.querySelector('.item-row-name').title === '@top_new' && $sc.scrollTop === 0 \
  && $S.rows()[0].getAttribute('aria-setsize') === '10001'"
ab eval "$sc.scrollTop = 5000" >/dev/null
expect "滚下去一点（离开最顶上）" "($S.eye()?.pos ?? 0) > 5" || { eye_report; false; }
sleep 0.3
ab eval "window.__before = { eye: $S.eye() }; window.__fakeShell.add({ authorHandle: 'below_new', lead: '滚在下面时新存的' })" >/dev/null
expect "滚在下面时新存一条：眼前那条不动，只是排位往后挪了一位" "$S.rows()[0]?.getAttribute('aria-setsize') === '10002' && $S.sameEye($S.eye(), window.__before.eye) && $S.eye().pos === window.__before.eye.pos + 1" || { eye_report; false; }
ab eval "$sc.scrollTop = 0" >/dev/null
expect "滚回最顶上：新存的那条在最上面" "$S.rows()[0]?.querySelector('.item-row-name').title === '@below_new'"
no_page_errors "长列表新存一条"

# —— 滚到整张列表的最底（第 1 段第 41 张工单）：离底几百像素时再滚到底、一小步一小步滚到底，都停在最底，最后一条整条露出来
# 防：滚到底那一下要卸掉上面滚出去的几行，上下的空白还是上一批的，页面短一截；浏览器把滚动位置往回夹，列表当成人往回滚了、照着钉回去，被推回去一大段，最后一条露不全
ab eval "(async () => { const sc = $sc; for (let i = 0; i < 40 && $S.rows().at(-1)?.getAttribute('aria-posinset') !== '10002'; i++) { sc.scrollTop = sc.scrollHeight; await new Promise((f) => setTimeout(f, 250)); } return true; })()" >/dev/null
expect "一路滚到最早那一条（一共 10002 条）" "$S.rows().at(-1)?.getAttribute('aria-posinset') === '10002'"
ab eval "(async () => { const sc = $sc, wait = (ms) => new Promise((f) => setTimeout(f, ms)), left = () => Math.round(sc.scrollHeight - sc.clientHeight - sc.scrollTop); const shown = () => { const box = sc.getBoundingClientRect(), last = $S.rows().at(-1); return last.getAttribute('aria-posinset') === '10002' && last.getBoundingClientRect().bottom <= box.bottom + 0.5; }; const jumps = []; for (const back of [900, 500, 150]) { sc.scrollTop = sc.scrollHeight - sc.clientHeight - back; await wait(300); sc.scrollTop = sc.scrollHeight; await wait(300); jumps.push({ back, left: left(), shown: shown() }); } sc.scrollTop -= 1500; await wait(300); const steps = []; for (let i = 0; i < 12; i++) { sc.scrollTop += 150; await wait(120); steps.push(left()); } window.__bottom = { jumps, steps, shown: shown() }; return true; })()" >/dev/null
bottom_report() { print -r -- "  当时（离底还有几像素）：$(ab eval 'JSON.stringify(window.__bottom)')"; }
check "离底 900、500、150 像素时滚到底：都停在最底，最后一条整条露出来（防：被推回去一大段）" "window.__bottom.jumps.every((j) => j.left === 0 && j.shown)" || { bottom_report; false; }
check "一次 150 像素一小步一小步滚到底：离底越来越近、最后停在最底（防：在差一条高的两个位置之间来回抖，到不了底）" "window.__bottom.steps.every((v, i) => i === 0 || v <= window.__bottom.steps[i - 1]) && window.__bottom.steps.at(-1) === 0 && window.__bottom.shown" || { bottom_report; false; }
no_page_errors "长列表滚到最底"
