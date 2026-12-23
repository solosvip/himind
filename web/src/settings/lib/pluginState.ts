// 浏览器插件连没连上（设置的浏览器插件页）：后台只记插件上次来说话、上次存下一条的时间（插件看着推特时一直来查哪些收过），
// 网页照时间说：几分钟内来过算「已连接」，来过但隔久了写「上次连上」，从没来过写怎么装。
// 插件报到时还说自己是哪一版（插件跟着himind走第 02 张）：「版本」那一行写出来，比 himind 附带的旧时说一句；
// 插件为了新版重新加载过、读到的还旧（第 03 张：不是从 himind 的插件文件夹装的），请用户重新安装。
import type { PluginStatus } from '../../bridge';
import { compareVersions, pluginConnected, pluginNeedsReinstall } from '../../plugin-guide';
import { agoText } from '../../shared';

export type PluginState = { kind: 'connected'; note: string } | { kind: 'away'; note: string } | { kind: 'never' };

export function pluginState(status: PluginStatus, now: Date): PluginState {
  if (!status.seenAt) return { kind: 'never' };
  const saved = status.savedAt ? `${agoText(status.savedAt, now)}保存过内容` : '尚未保存过内容';
  if (pluginConnected(status, now)) return { kind: 'connected', note: `已连接 · ${saved}` };
  return { kind: 'away', note: `未连接 · 上次连接：${agoText(status.seenAt, now)}` };
}

/** 「版本」那一行：Chrome 里的插件是哪一版，比 himind 附带的旧时 note 说一句；没报到过（旧插件不报到）是 null */
export function pluginVersion(status: PluginStatus): { value: string; note: string | null } | null {
  if (!status.version) return null;
  if (status.bundled === null || compareVersions(status.version, status.bundled) >= 0) return { value: status.version, note: null };
  const note = pluginNeedsReinstall(status)
    ? `插件不是从 himind 的插件文件夹安装的，无法自动更新到 ${status.bundled}，请重新安装`
    : `himind 附带的是 ${status.bundled}，Chrome 中的插件尚未更新`;
  return { value: status.version, note };
}
