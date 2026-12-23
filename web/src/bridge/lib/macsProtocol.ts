// 换了 Mac、旧的那台已不用时（备份整理第 11 张）：点「已不用」先问后台，旧的那台在备份里多存了哪几条（这台没有、也不是这台删掉的），
// 确认框里写几条、前几条的标题；答「并入」时 macs 那条带 merge，后台照「从备份恢复」那条路把它们连文件取回来（进度在「整理备份」那一行）。
// 照后台的 app/Sources/Shared/BackupMacs.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
import { isCount, isFields } from './protocol';

/** GET：另一台多存了哪几条；读不到它的备份（硬盘没连、服务器连不上）回 failed 说为什么 */
export const BACKUP_MACS_EXTRA_PATH = '/v1/backup/macs/extra';

/** 另一台叫什么、多存了几条、前几条是哪个来源的什么（最多 MAC_EXTRA_TITLES 条，新存的在前；标题照整理备份的写法：一行、最多 120 个字） */
export interface MacExtra {
  name: string;
  count: number;
  items: { source: string; title: string }[];
}

export const MAC_EXTRA_TITLES = 3;

export function parseMacExtra(body: unknown): MacExtra | null {
  if (!isFields(body) || typeof body.name !== 'string' || !isCount(body.count) || !Array.isArray(body.items)) return null;
  const items = body.items.map((one: unknown) =>
    isFields(one) && typeof one.source === 'string' && typeof one.title === 'string' ? { source: one.source, title: one.title } : null,
  );
  if (items.some((one) => one === null) || items.length > body.count || items.length > MAC_EXTRA_TITLES) return null;
  return { name: body.name, count: body.count, items: items as MacExtra['items'] };
}
