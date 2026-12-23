/* PROTOTYPE — 两指横划的「一次」：手指在板上和抬手后的惯性合成一次；静止 160ms 才结束。
   窗口返回和图片轮播共用这份切分，调用处明写谁接管、惯性中能不能重新起划、结束后冷却多久。 */
(function () {
  const QUIET_MS = 160;
  const uses = [];

  const oneSwipe = options => {
    const { name, restartDuringMomentum, cooldownAfterEnd, beginGesture, canRestart = () => true, onStart = () => {}, onWheel, onEnd = () => {} } = options;
    const record = { name, restartDuringMomentum, cooldownAfterEnd, beginsGesture: typeof beginGesture === 'function', handlesWheel: typeof onWheel === 'function' };
    const old = uses.findIndex(x => x.name === name); if (old < 0) uses.push(record); else uses[old] = record;
    let cur = null, quietTill = 0;
    const end = () => {
      const done = cur; cur = null;
      quietTill = performance.now() + cooldownAfterEnd;
      onEnd(done.value);
    };
    return e => {
      const now = performance.now(), d = Math.abs(e.deltaX);
      if (!cur) {
        if (now < quietTill) return;
        const value = beginGesture(e);
        if (!value) return;
        cur = { value, used: false, peak: 0, low: 0, t: 0 };
        onStart(value, e, false);
      } else {
        const again = restartDuringMomentum && cur.used && cur.low < cur.peak / 3 && d > cur.low * 3 && d >= 8 && canRestart(cur.value, e);
        if (again) { cur.used = false; onStart(cur.value, e, true); }
        else if (cur.used) { cur.peak = Math.max(cur.peak, d); cur.low = Math.min(cur.low, d); }
      }
      clearTimeout(cur.t); cur.t = setTimeout(end, QUIET_MS);
      onWheel(cur.value, e, { used: () => cur.used, use: () => { cur.used = true; cur.peak = cur.low = d; } });
    };
  };
  oneSwipe.rules = { quietAfterLastEvent: QUIET_MS, tracksMomentumPeakAndLow: true };
  oneSwipe.uses = uses;
  HM.oneSwipe = oneSwipe;
})();
