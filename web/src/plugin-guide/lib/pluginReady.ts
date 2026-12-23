// 插件装好了没有（插件跟着himind走第 04 张）：安装引导照它翻到「插件已连接」、第一次打开照它跳过这一屏；
// 设置「收集」页的「已连接」也照这里的「几分钟内来过」算（settings 的 pluginState.ts）。
import type { PluginStatus } from '../../bridge';

/** 隔这么久没来说话就不算连着（插件每两分钟报到一次，开着推特时每次翻页都来查；后台隔 30 秒才记一回） */
export const CONNECTED_WITHIN = 5 * 60_000;

/** 插件几分钟内来说过话 */
export function pluginConnected(status: PluginStatus, now: Date): boolean {
  return status.seenAt !== null && now.getTime() - status.seenAt.getTime() <= CONNECTED_WITHIN;
}

/** 插件为了 himind 带的新版重新加载过、读到的还旧：不是从 himind 的插件文件夹装的，要照引导重装（第 03 张） */
export function pluginNeedsReinstall(status: PluginStatus): boolean {
  return status.stuck && status.version !== null && status.bundled !== null && compareVersions(status.version, status.bundled) < 0;
}

/** 装好了：连着，也不用重装 */
export function pluginReady(status: PluginStatus, now: Date): boolean {
  return pluginConnected(status, now) && !pluginNeedsReinstall(status);
}

/** 比两个版本（点隔开的几段数字，少的段当 0）：a 旧是负数、一样是 0、a 新是正数 */
export function compareVersions(a: string, b: string): number {
  const x = a.split('.').map(Number);
  const y = b.split('.').map(Number);
  for (let i = 0; i < Math.max(x.length, y.length); i += 1) {
    const diff = (x[i] ?? 0) - (y[i] ?? 0);
    if (diff !== 0) return Math.sign(diff);
  }
  return 0;
}
