// 导出放哪（下载与导出，2026-12-05 用户看过小样，照 Safari 设置里「文件下载位置」那样）：设置「资料库」里定导出到一个文件夹
// （默认「下载」，可以换成别的），点导出直接存进去、不弹面板；或者每次询问（弹系统选位置的面板，从上回选的打开，选了记下来）。
// 只管「导出」——存到电脑上别处；「下载」是存进资料库，不归它管。
// 记在后台的设置里（export_ask、export_folder，空字是「下载」），本机网页里留一份：刚打开、后台还没回话时菜单先照它写（和纸一样）。
// 文件夹找不到了（移动硬盘拔了）外框退回「下载」，导的地方照 fellBack 说一句。
// 菜单里导出那几项不管问不问都不带「…」（2026-12-01 用户定界面文字一律不带省略号，DESIGN.md「十五」）。
import { useSyncExternalStore } from 'react';
import type { ExportPlace, ExportPurpose, WindowShell } from '../../bridge';
import { showToast } from '../../parts';

/** ask：每次询问；folder：导出到的文件夹，空字是「下载」（每次询问时是上回选的，面板从它打开） */
export interface ExportSetting {
  ask: boolean;
  folder: string;
}

const KEY = 'himind.exportPlace';
const DEFAULT: ExportSetting = { ask: false, folder: '' };
const listeners = new Set<() => void>();
let setting: ExportSetting = readCache() ?? DEFAULT;
let shell: WindowShell | null = null;
/** 改了还没存进后台的回数：这时后台回的旧设置不拿来盖 */
let saving = 0;

function readCache(): ExportSetting | null {
  try {
    const saved = JSON.parse(localStorage.getItem(KEY) ?? 'null') as Partial<ExportSetting> | null;
    if (saved && typeof saved.ask === 'boolean' && typeof saved.folder === 'string') return { ask: saved.ask, folder: saved.folder };
  } catch {
    // 读不到、存坏了：照默认，后台回话了再改
  }
  return null;
}

function set(next: ExportSetting) {
  if (next.ask === setting.ask && next.folder === setting.folder) return;
  setting = next;
  try {
    localStorage.setItem(KEY, JSON.stringify(next));
  } catch {
    // 存不下（私密模式、存储被关）：下回打开先照默认写，后台回话了再改
  }
  for (const listener of listeners) listener();
}

/** 接上外框：问后台要记着的；后台这会儿没开，等它开了再要 */
export function startExportPlace(windowShell: WindowShell): () => void {
  shell = windowShell;
  const load = async () => {
    const result = await windowShell.settings.read();
    if (result.ok && !saving) set({ ask: result.value.exportAsk, folder: result.value.exportFolder });
  };
  void load();
  return windowShell.subscribe((event) => {
    if (event.type === 'agent' && event.online) void load();
  });
}

export const exportSetting = (): ExportSetting => setting;

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

export const useExportSetting = () => useSyncExternalStore(subscribe, exportSetting);

/** 改导出放哪（设置页的下拉框、每次询问时选了别的文件夹）：先照改的写，存不进后台说一声、退回去 */
export async function setExportSetting(next: ExportSetting): Promise<void> {
  const before = setting;
  set(next);
  if (!shell) return;
  saving += 1;
  const result = await shell.settings.change({ exportAsk: next.ask, exportFolder: next.folder });
  saving -= 1;
  if (result.ok) return;
  if (setting === next) set(before);
  showToast(result.reason === 'offline' ? '无法连接后台，导出位置未能保存' : `导出位置未能保存：${result.message}`, { icon: 'alert' });
}

/** 导出前问外框放哪（照设置；purpose 是 setting 的一定弹面板）。每次询问时选了的记下来，下回面板从它打开。
 *  点了取消、问不到（提示条说过了）是 null；还没接上外框（检查里单独画的零件）当作导出到「下载」 */
export async function placeExport(purpose: ExportPurpose): Promise<ExportPlace | null> {
  if (!shell) return { path: '', downloads: true, fellBack: false };
  const { ask, folder } = setting;
  const result = await shell.exports.place({ purpose, ask, folder });
  if (!result.ok) {
    showToast(`无法确定导出位置：${result.message}`, { icon: 'alert' });
    return null;
  }
  const place = result.value;
  if (place && ask && purpose !== 'setting') {
    const chosen = place.downloads ? '' : place.path;
    if (chosen !== folder) void setExportSetting({ ask: true, folder: chosen });
  }
  return place;
}

/** 文件夹叫什么：「下载」写「下载」，别的写最后一层的名字 */
export const folderName = (path: string) => (path === '' ? '下载' : (path.split('/').filter(Boolean).at(-1) ?? path));

/** 导到哪了，给提示条用：「下载」写「下载」，别的写最后一层的名字 */
export const placeName = (place: ExportPlace) => (place.downloads ? '下载' : folderName(place.path));

/** 设置里记着的文件夹找不到、退回「下载」时，提示条先说的那半句 */
export const fellBackText = () => `找不到「${folderName(setting.folder)}」文件夹，已改为导出到「下载」`;

/** 给人看的路径：家目录写成 ~ */
export const folderPath = (path: string) => path.replace(/^\/Users\/[^/]+/, '~');
