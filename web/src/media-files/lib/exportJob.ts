// 导出这件活：整条收藏（媒体下载第 04 张，菜单「导出」下的三样）和一个视频的一档（下载与导出第 04 张，「导出视频 ▸」）都走这里——
// 先问导出放哪（设置里定了文件夹的直接导进去，定的找不到了退回「下载」并说一声；选了每次询问的弹面板，点了取消什么都不做），再叫后台开始导。
// 在导的时候隔一会儿问一次导到哪了（侧栏底下的任务条照它画进度、能取消，app 的 TaskFoot）；看着它从「在导」变成导完、取消了，
// 右下角出一句（exportNote），能点开导好的。窗口关了后台照样导，再开时接着画进度。
// 一次只导一批，记在这里一份（和导出放哪一样），列表、详情、任务条都来这里要，不用从最外层一层层递下去。
// 导的里面有 YouTube 视频、没下到本机的哔哩哔哩视频，下载工具还没下（YouTube这条线第 09 张）：后台不开始、说要先下，问一句，答应了带上 tools 再开始一回。
import { useSyncExternalStore } from 'react';
import type { ExportFormat, ExportPlace, ExportState, ExportVideo, ItemExportFormat, Result, WindowShell } from '../../bridge';
import { showToast } from '../../parts';
import { askTools } from './askTools';
import { exportNote } from './exportNote';
import { fellBackText, placeExport, placeName } from './exportPlace';

const POLL_MS = 500;

const listeners = new Set<() => void>();
let shell: WindowShell | null = null;
let state: ExportState | null = null;
let timer: ReturnType<typeof setInterval> | null = null;
/** 这一批导到哪（问外框回的）：导完那句照它写「下载」还是文件夹名、要不要先说退回了；窗口重开过就没有了 */
let place: ExportPlace | null = null;

const failed = (result: Extract<Result<unknown>, { ok: false }>) => (result.reason === 'offline' ? '无法连接后台，未能导出' : `导出失败：${result.message}`);

function apply(next: ExportState) {
  const before = state;
  state = next;
  for (const listener of listeners) listener();
  if (next.phase === 'running' && !timer) timer = setInterval(ask, POLL_MS);
  if (next.phase !== 'running' && timer) {
    clearInterval(timer);
    timer = null;
  }
  if (before?.phase !== 'running' || next.phase === 'running') return;
  const note = exportNote(next, place && { name: placeName(place), fellBack: place.fellBack ? fellBackText() : null });
  const open = note.open;
  const reveal = async () => {
    const shown = open && (await shell?.exports.reveal(open));
    if (shown && !shown.ok) showToast(`无法打开：${shown.message}`, { icon: 'alert' });
  };
  showToast(note.message, { icon: note.icon, actions: open ? [{ label: note.action, onClick: () => void reveal() }] : [] });
}

function ask() {
  void shell?.exports.state().then((result) => result.ok && apply(result.value));
}

/** 接上外框：问后台现在导到哪了（窗口重开时接着画进度）；后台重开了再问一回 */
export function startExportJob(windowShell: WindowShell): () => void {
  shell = windowShell;
  ask();
  return windowShell.subscribe((event) => {
    if (event.type === 'agent' && event.online) ask();
  });
}

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

/** 现在导得怎样（还没问到是 null）：任务条照它画进度 */
export const useExportJob = () => useSyncExternalStore(subscribe, () => state);

/** 问导出放哪，再叫后台开始导；点了取消、开始不了（提示条说过了）什么都不做 */
async function begin(ids: readonly number[], format: ExportFormat, purpose: 'items' | 'files', video?: ExportVideo, lines?: number) {
  if (!shell || !ids.length) return;
  const placed = await placeExport(purpose);
  if (!placed) return;
  let started = await shell.exports.start(ids, format, placed.path, video, false, lines);
  if (!started.ok && started.reason === 'tools') {
    if (!(await askTools(started.message, '导出'))) return;
    started = await shell.exports.start(ids, format, placed.path, video, true, lines);
  }
  if (!started.ok) return void showToast(failed(started), { icon: 'alert' });
  place = placed;
  // 整条的导完那句说的是导好几条，退回「下载」先说一声；一个视频的导完那句连着说（和导出一张图一样）
  if (placed.fellBack && !video) showToast(fellBackText(), { icon: 'alert' });
  apply(started.value);
}

/** 菜单「导出」下的三样：每条导成导出文件夹里的一个文件夹；lines 是「导出 ▸ 视频 ▸」下一级挑的几 p（YouTube 视频，第 10 张） */
export function exportItems(items: readonly { id: number }[], format: ItemExportFormat, lines?: number) {
  void begin(
    items.map((item) => item.id),
    format,
    'items',
    undefined,
    lines,
  );
}

/** 「导出视频 ▸」里的一档：导成导出文件夹里的一个 MP4（名字重了后台加「 2」） */
export function exportVideo(item: number, video: ExportVideo) {
  void begin([item], 'video', 'files', video);
}

/** 任务条上的「取消导出」 */
export async function cancelExport() {
  if (!shell) return;
  const result = await shell.exports.cancel();
  if (result.ok) apply(result.value);
  else ask();
}
