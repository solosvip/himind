// 触控板两指横划的「一次」（照新原型 划动.js）：手指在板上划的、抬手后的惯性合成一次，最后一下以后静止 160ms 才算结束。
// 窗口的返回前进、看图翻页共用这一份切分；用的地方只写明：这一下谁接管（beginGesture）、惯性里能不能重新起一划、结束后冷却多久。
// 惯性里「重新起一划」：这一次已经用掉了（翻过一页），惯性在减弱（低谷不到峰值的三分之一），这一下又比低谷大三倍、至少 8——是手指又划了一下。

/** 划完最后一下以后静止多久算这一次结束 */
export const QUIET_MS = 160;

export interface SwipeEvent {
  deltaX: number;
}

export interface SwipeUse<T, E extends SwipeEvent = WheelEvent> {
  /** 惯性里手指又划了一下，算不算新的一划（看图翻页算；窗口返回不算，误触一次就退整页） */
  restartDuringMomentum: boolean;
  /** 结束以后多久不起新的一划（毫秒；免得惯性的尾巴又算一次） */
  cooldownAfterEnd: number;
  /** 这一下要不要接管：要就回这一次要带着的东西，不要回 null */
  beginGesture(event: E): T | null;
  /** 惯性里又划了一下时，还能不能再起一划（比如翻到头了） */
  canRestart?(value: T, event: E): boolean;
  onStart?(value: T, event: E, restarted: boolean): void;
  /** 每一下都交给它；mark.use() 记下这一次用掉了（翻过一页、退过一步） */
  onWheel(value: T, event: E, mark: { used(): boolean; use(): void }): void;
  onEnd?(value: T): void;
}

/** 做一个切分器：滚轮事件一个个交给它 */
export function oneSwipe<T, E extends SwipeEvent = WheelEvent>(use: SwipeUse<T, E>): (event: E) => void {
  let cur: { value: T; used: boolean; peak: number; low: number; timer: ReturnType<typeof setTimeout> | undefined } | null = null;
  let quietTill = 0;
  const end = () => {
    const done = cur;
    cur = null;
    quietTill = performance.now() + use.cooldownAfterEnd;
    if (done) use.onEnd?.(done.value);
  };
  return (event) => {
    const d = Math.abs(event.deltaX);
    if (!cur) {
      if (performance.now() < quietTill) return;
      const value = use.beginGesture(event);
      if (value === null) return;
      cur = { value, used: false, peak: 0, low: 0, timer: undefined };
      use.onStart?.(value, event, false);
    } else {
      const again = use.restartDuringMomentum && cur.used && cur.low < cur.peak / 3 && d > cur.low * 3 && d >= 8 && (use.canRestart?.(cur.value, event) ?? true);
      if (again) {
        cur.used = false;
        use.onStart?.(cur.value, event, true);
      } else if (cur.used) {
        cur.peak = Math.max(cur.peak, d);
        cur.low = Math.min(cur.low, d);
      }
    }
    const now = cur;
    clearTimeout(now.timer);
    now.timer = setTimeout(end, QUIET_MS);
    use.onWheel(now.value, event, {
      used: () => now.used,
      use: () => {
        now.used = true;
        now.peak = d;
        now.low = d;
      },
    });
  };
}
