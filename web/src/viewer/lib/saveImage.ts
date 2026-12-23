// 看大图里的「导出图片」（第 1 段第 20 张工单，规格用户故事 43；下载与导出第 03 张把「存储」统一叫「导出」）：选 WebP 还是 PNG，
// 外框把资料库里那张原图存进导出到的文件夹（WebP 原样拷一份，PNG 由外框转），尺寸是原图。导好了提示条写导到哪、导成了什么名字，带「在访达中显示」。
// 导到哪照设置（下载与导出「导出放哪」，media-files 的 placeExport）：直接存进定好的文件夹，或者每次询问；定好的找不到了退回「下载」并说一声。
// 动图只有一种：原样导成 MP4（待定第 42 张），按钮点了直接导，不出菜单。
// 只记了原地址的（没下载的，待定第 42 张）：外框叫后台从原网站取原尺寸那张再存，取的时候提示条写「正在从原网站获取原图」；
// 原网站已经拿不到了，说「原图已不可访问」，叫 onGone（看大图那一张换成替换图、按钮灰掉）。取来的只存进导出到的文件夹，不放进资料库。
import type { ImageFormat, Shell } from '../../bridge';
import { fellBackText, placeExport, placeName } from '../../media-files';
import { showToast, unavailableLabel, type MenuEntry } from '../../parts';
import type { ViewImage } from './viewerModel';

/** 「导出图片」那个菜单：两种格式，右边一句话说各自好在哪（照新原型） */
export function saveEntries(shell: Shell, image: ViewImage, onGone: () => void): MenuEntry[] {
  return [{ kind: 'heading', label: '导出图片' }, ...formatEntries(shell, image, onGone)];
}

/** 两种格式那两项（详情里右键的「导出图片 ▸」下一级就是它们）；电脑上拖进来的不是 WebP，第一项是原文件 */
export function formatEntries(shell: Shell, image: ViewImage, onGone: () => void): MenuEntry[] {
  const first: MenuEntry = image.src?.startsWith('himind://files/local/')
    ? { label: '原文件', shortcut: '不转换', onSelect: () => void saveImage(shell, image, 'original', onGone) }
    : { label: 'WebP', shortcut: '体积小', onSelect: () => void saveImage(shell, image, 'webp', onGone) };
  return [first, { label: 'PNG', shortcut: '兼容性好', onSelect: () => void saveImage(shell, image, 'png', onGone) }];
}

export async function saveImage(shell: Shell, image: ViewImage, format: ImageFormat, onGone: () => void) {
  if (image.src === null) return;  // 拿不到了的没有图可导（导出的按钮本来就灰着）
  const place = await placeExport('files');
  if (!place) return;  // 点了取消
  const waiting = image.remote ? showToast('正在从原网站获取原图', { icon: 'export' }) : null;
  const result = await shell.saveImage(image.src, format, image.name, place.downloads ? undefined : place.path);
  waiting?.close();
  if (!result.ok) {
    const lost = unavailableLabel('image');
    if (image.remote && result.message === lost) {
      showToast(lost, { icon: 'alert' });
      onGone();
      return;
    }
    showToast(`导出失败：${result.reason === 'offline' ? '无法连接后台' : result.message}`, { icon: 'alert' });
    return;
  }
  const { path } = result.value;
  const file = path.slice(path.lastIndexOf('/') + 1);
  showToast(place.fellBack ? `${fellBackText()}：${file}` : `已导出到「${placeName(place)}」：${file}`, {
    icon: 'export',
    actions: [{ label: '在访达中显示', onClick: () => void reveal(shell, path) }],
  });
}

async function reveal(shell: Shell, path: string) {
  const result = await shell.revealSaved(path);
  if (!result.ok) showToast(`无法打开访达：${result.message}`, { icon: 'alert' });
}
