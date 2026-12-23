// 详情里「从备份恢复」（备份整理第 10 张，照用户点过头的小样）：只在备份里的图片、视频（后台的 ItemDetail.Backup）的替换图上一颗按钮、右键菜单一项。
// 点了照整理备份的「决定」把这一条的都定成恢复（一条收藏的几个文件一起定，和整理备份里一样），后台在后面取回来；
// 取回来以后后台推送「这条变了」，详情再要一次就是存好的图，按钮跟着没了。写什么照 restoreLook.ts 算。
// 窗口打开时交来整扇窗口的外框（startRestore，备份的那几条只在它上面）；开着的详情把它那份交给这里（holdBackup）：
// 菜单在点右键那一刻照它判有没有这一项；按钮自己的那份跟着详情画，和这里是同一份。
// 等着备份位置连上时，每 5 秒问一回后台连上没有（几处按钮一起等也只问一回）。
import { useEffect, useSyncExternalStore } from 'react';
import type { BackupDestination, DetailBackup, WindowShell } from '../../bridge';
import { showToast, type MenuEntry } from '../../parts';
import { restorable, restoreLook, type RestoreLook } from './restoreLook';

/** 等着备份位置连上时，隔多久问一回 */
export const ASK_PLACES_MS = 5000;

type RestoreShell = Pick<WindowShell, 'backup'>;

/** 刚点了：sending 是后台还没回话，sent 是后台说定好了、等下一份详情（之后的都照详情画） */
type Asked = false | 'sending' | 'sent';

interface Held {
  backup: DetailBackup;
  asked: Asked;
}

let shell: RestoreShell | null = null;
const held = new Map<number, Held>();
let places: BackupDestination[] | null = null;
let askedAt = 0;
let version = 0;
const listeners = new Set<() => void>();

function changed() {
  version += 1;
  for (const one of listeners) one();
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

export function startRestore(windowShell: RestoreShell) {
  shell = windowShell;
}

/** 开着的详情（一条收藏）那份；关了交 null */
export function holdBackup(item: number, backup: DetailBackup | null) {
  const before = held.get(item);
  if (!backup) {
    if (!before) return;
    held.delete(item);
    return changed();
  }
  // 后台说定好以后来的详情是新的，照它画（取回来时一下就没成的，这一份已经带着原因，不能还当刚点）；
  // 后台还没回话时来的：都定成恢复、没有原因的才是这一下定上的，带着原因的是上一回没成的
  const asked = before?.asked ?? false;
  const settled = asked === 'sent' || (backup.restoring && backup.problem === null);
  held.set(item, { backup, asked: settled ? false : asked });
  changed();
}

function setAsked(item: number, asked: Asked, from?: Asked) {
  const one = held.get(item);
  if (one && (from === undefined || one.asked === from)) held.set(item, { ...one, asked });
  changed();
}

async function askPlaces() {
  if (!shell || Date.now() - askedAt < ASK_PLACES_MS - 500) return;
  askedAt = Date.now();
  const reply = await shell.backup.state();
  if (!reply.ok) return;
  places = reply.value.destinations;
  changed();
}

/** 把这一条只在备份里的都定成恢复 */
export async function restoreItem(item: number) {
  const one = held.get(item);
  if (!shell || !one || one.asked) return;
  setAsked(item, 'sending');
  const { folder, kinds } = one.backup;
  const result = await shell.backup.tidy.decide(kinds.map((kind) => ({ kind, folder, choice: 'restore' as const })));
  if (result.ok) {
    places = result.value.destinations;
    askedAt = Date.now();
    // 回话前新的详情已经到了的，不用再等
    return setAsked(item, 'sent', 'sending');
  }
  setAsked(item, false);
  showToast(result.reason === 'offline' ? '无法连接后台，未能恢复' : `未能恢复：${result.message}`, { icon: 'alert' });
}

/** 开着的详情交来的那份（看大图里的替换图照它画按钮）；没有是 null */
export function useHeldBackup(item: number | undefined): DetailBackup | null {
  useSyncExternalStore(subscribe, () => version);
  return item === undefined ? null : (held.get(item)?.backup ?? null);
}

/** 按钮那一处：backup 是详情里画的那份 */
export function useRestoreLook(item: number, backup: DetailBackup): RestoreLook {
  useSyncExternalStore(subscribe, () => version);
  const look = restoreLook(backup, !!held.get(item)?.asked, places);
  const waiting = look.phase === 'waiting';
  const unknown = look.phase === 'busy' && places === null;
  useEffect(() => {
    if (!(waiting || unknown)) return;
    void askPlaces();
    if (!waiting) return;
    const timer = setInterval(() => void askPlaces(), ASK_PLACES_MS);
    return () => clearInterval(timer);
  }, [waiting, unknown]);
  return look;
}

/** 右键菜单那一项：这一条只在备份里有这个文件、还没在恢复（在恢复的不出这一项） */
export function restoreEntries(item: number | undefined, files: { image?: string | null; video?: string | null }): MenuEntry[] {
  const one = item === undefined ? undefined : held.get(item);
  if (item === undefined || !one || !restorable(one.backup, files)) return [];
  const { phase } = restoreLook(one.backup, !!one.asked, places);
  return phase === 'ready' || phase === 'failed' ? [{ label: '从备份恢复', icon: 'download', onSelect: () => void restoreItem(item) }] : [];
}

/** 小测试用：从头来 */
export function resetRestore() {
  held.clear();
  places = null;
  askedAt = 0;
  changed();
}
