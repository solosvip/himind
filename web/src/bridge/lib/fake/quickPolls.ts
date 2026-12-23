// 界面隔几秒问一次后台（收件箱和插件 5 秒、手机收件 3 秒、统计 2 秒……），都用 setInterval。
// 检查里改了后台的数，得干等到它下一次问才看得到：2026-12-23 数过，网页检查一半的时间耗在这上面。
// 检查里开的页带着 ?rush（pace.ts）：这种隔几秒一次的走快十倍；谁在问、问什么、几时不问了，一样不变。
// 半秒以内的本来就快，十秒以上的是「几分钟前」那种表，都不动。

const FROM_MS = 500;
const TO_MS = 10_000;
const TIMES = 10;
const LEAST_MS = 100;

export function quicker(ms: number | undefined): number | undefined {
  return ms !== undefined && ms >= FROM_MS && ms <= TO_MS ? Math.max(LEAST_MS, ms / TIMES) : ms;
}

/** 这一页的 setInterval 换成走得快的 */
export function quickenPolls(page: { setInterval: unknown }) {
  const real = page.setInterval as (run: TimerHandler, ms?: number, ...rest: unknown[]) => number;
  page.setInterval = (run: TimerHandler, ms?: number, ...rest: unknown[]) => real.call(page, run, quicker(ms), ...rest);
}
