# 网页检查：设置的一页刚进来（browserCheck.sh 拼进来跑，待定第 76 张）。
# 头一次进来等数据回来再露，露出来就是对的样子（开关不先画成关着再滑开，几行不先没有再冒出来）；再进来照上次读到的画，不用等；
# 后台太慢时不一直空着；离开时在备份、回来已经备份完的，不一进来就弹「备份完成」。
F=window.__firstLook
open_settings_page
# 每一帧记下：看不看得见、每个开关开没开着和圆点在哪、有几行、按钮灰不灰
ab eval "window.__firstLook = (() => {
  const T = window.__set, frames = [];
  const look = (tab) => {
    const page = T.\$('.settings[data-tab=\"' + tab + '\"]');
    if (!page) return null;
    return { seen: getComputedStyle(page).visibility === 'visible', reading: page.textContent.includes('正在读取'), look: JSON.stringify([
      T.\$\$('[role=switch]', page).map((s) => [s.getAttribute('aria-label'), s.getAttribute('aria-checked'), s.disabled, Math.round((T.box(s.firstElementChild).left - T.box(s).left) * 10)]),
      T.\$\$('.set-row', page).length, Math.round(T.box(page).height), T.\$\$('button', page).map((b) => b.disabled)]) };
  };
  // 后台隔多久回：点进来当场去要的（头一拨）过 wait 毫秒，头一样回来以后才去要的过 later 毫秒。照先后分，不照过了多久分，机器慢也不会认错
  const pace = (wait, later = wait) => {
    let asked = false, back = false;
    Object.defineProperty(window.__fakeShell, 'wait', { configurable: true, get() {
      if (!asked) { asked = true; setTimeout(() => (back = true), wait); }
      return back ? later : wait;
    } });
  };
  return {
    frames,
    async go(tab, wait, ms, { stall = 0, later } = {}) {
      pace(wait, later);
      frames.length = 0;
      // 点进来紧接着网页卡住 stall 毫秒（主线程被别的活占住；排成点击之后的下一件活，和点击不在同一件里）
      if (stall) setTimeout(() => { const until = performance.now() + stall; while (performance.now() < until); }, 0);
      T.tab(tab).click();
      const start = performance.now();
      // 量满 ms 毫秒、且看得见的至少量到 8 帧（最多 5 秒）：机器忙时页面会一秒都不画一帧（待定 95，CI 里 900 毫秒只量到第 1052 毫秒那一帧），
      // 不画的那段用户也看不到，接着量到够数就行，不算没过。数的是看得见的：下面判「看得见的多于 5 帧」，
      // 原来连没露的一起数，露出来后机器一卡，量满 8 帧时只有 5 帧看得见，差一帧判没过（待定 95，2026-12-04 #356 的 CI）
      while ((performance.now() - start < ms || frames.filter((one) => one.seen).length < 8) && performance.now() - start < 5000) {
        await new Promise((done) => requestAnimationFrame(done));
        const one = look(tab);
        if (one) frames.push({ at: Math.round(performance.now() - start), ...one });
      }
      pace(0);
      return true;
    },
    seen: () => frames.filter((one) => one.seen),
    steady: () => new Set(frames.filter((one) => one.seen).map((one) => one.look)).size === 1,
    // 只印变了样的那几帧：一帧帧全印，印满了还没印到变的那一下（待定第 276 张）
    show: () => JSON.stringify(frames.filter((one, n) => !n || one.seen !== frames[n - 1].seen || one.look !== frames[n - 1].look)
      .map((one) => [one.at, one.seen, one.look])).slice(0, 3000),
  };
})(); window.__fakeShell.phone.on = true; (() => { const at = new Date(Date.now() - 600000).toISOString(); Object.assign(window.__fakeShell.backup, { password: true, schedule: { mode: 'hours', hours: 1, hour: 12, only_on_power: true }, destinations: [{ id: 'a1b2c3d4', kind: 'folder', name: 'T7', location: '/Volumes/T7/himind备份', reachable: true, last_at: at, last_ok_at: at, last_result: 'ok', last_files: 3 }] }); return true; })()" >/dev/null
ab eval "$T.key('Comma', ',')" >/dev/null
expect "打开设置" "!!$T.\$('.settings')"
for tab in 收集 'AI 功能' 备份; do
  # 一页最多等 150 毫秒就露，所以要的几样都得点进来当场去要。等别的回来才去要的，这里过 400 毫秒才回，露出来以后一定还要冒（待定第 276 张）；
  # 当场去要的 40 毫秒就回：原来靠「一趟 100 毫秒、两趟超过 150」来分，机器一慢，一趟也超（待定 291）
  ab eval "$T.tab('关于').click()" >/dev/null
  expect "（先到「关于」）" "$T.title() === '关于'"
  ab eval "$F.go('$tab', 40, 900, { later: 400 })" >/dev/null
  check "头一次进「$tab」：数据回来再露出来，露出来就是最后的样子（防：开关先画成关着再滑开，几行先没有再冒出来）" "$F.seen().length > 5 && $F.steady() && !$F.seen().some((one) => one.reading) || $F.show()"
  check "「$tab」里开着的开关画成开着（防：一直照没数据的画，前后一样也算过）" "JSON.parse($F.seen()[0].look)[0].some((s) => s[1] === 'true') || $F.show()"
  check "「$tab」的数据回来马上就露，不等满时间" "$F.frames.filter((one) => !one.seen && one.look === $F.seen()[0].look).length <= 2 || $F.show()"
  ab eval "$T.tab('关于').click()" >/dev/null
  expect "（再到「关于」）" "$T.title() === '关于'"
  ab eval "$F.go('$tab', 300, 900)" >/dev/null
  check "再进「$tab」：后台还没回来就照上次的画好，一帧都不空着，回来了也不动" "$F.frames.every((one) => one.seen) && $F.steady() && !$F.frames.some((one) => one.reading) || $F.show()"
done
# 点进来紧接着网页卡住 1 秒，卡住结束后 75 毫秒数据回来：照样等数据回来再露（待定第 95 张顺带发现）。
# 数据点进来时就去要了，1075 毫秒回：原来等数据的钟从点进来数 150 毫秒，卡住一结束就到点，照没数据的先露，75 毫秒后「允许其他程序使用」那一组才冒出来；
# 钟晚到一大截就是卡住过，从卡住结束起再等 150 毫秒，数据先回（两边各差 75 毫秒，不靠碰运气）。
# 用「给其他 AI 用」：头一次进要等它的数据；「允许其他程序使用」开着，开关有得滑
ab eval "window.__fakeShell.local.sharing.on = true; $T.tab('关于').click()" >/dev/null
expect "（先到「关于」）" "$T.title() === '关于'"
ab eval "$F.go('给其他 AI 用', 1075, 1600, { stall: 1000 })" >/dev/null
check "卡住 1 秒以后头一次进「给其他 AI 用」：露出来就是最后的样子（防：钟在卡住时走完，照没数据的先露，开关、几行随后才冒出来）" "$F.seen().length > 5 && $F.steady() && !$F.seen().some((one) => one.reading) \
  || $F.show()"
check "「给其他 AI 用」开着的开关画成开着、头一帧是等过的（检查自己的准备）" "JSON.parse($F.seen()[0].look)[0].some((s) => s[1] === 'true') && !$F.frames[0].seen || $F.show()"
# 在备份时离开，回来时已经备份完了
ab eval "window.__fakeShell.backup.running = { phase: 'upload', destination: 'a1b2c3d4', fraction: 0.5 }; $T.tab('关于').click()" >/dev/null
expect "（到「关于」）" "$T.title() === '关于'"
ab eval "$T.tab('备份').click()" >/dev/null
expect "正在备份时进「备份」" "$T.row('立即备份')?.querySelector('button')?.textContent === '正在备份'"
ab eval "$T.tab('关于').click()" >/dev/null
expect "（再到「关于」）" "$T.title() === '关于'"
ab eval "window.__fakeShell.backup.running = null; $T.tab('备份').click()" >/dev/null
expect "离开时在备份、回来已经备份完了：按钮照现在的" "$T.row('立即备份')?.querySelector('button')?.textContent === '立即备份'"
check "不一进来就弹「备份完成」（防：把离开以前的和现在的比）" "document.querySelectorAll('.toast').length === 0"
ab eval "$F.go('资料库', 700, 600)" >/dev/null
check "后台慢：等一小会儿就先露出来，写着正在读取，不一直空着" "(() => { const first = $F.seen()[0]; return !!first && first.at >= 100 && first.at < 450 && first.reading || $F.show(); })()"
expect "数据回来了照样换上" "!$T.\$('.settings').textContent.includes('正在读取')"
no_page_errors "设置刚进来"
