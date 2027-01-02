// 详情里一张图上点右键，菜单最前面多的几项（待定第 48 张，2026-11-28 用户定「详情里可以加上一些操作，包括下载图片视频」）：
// 「看大图」（和点这张图一样，从它放大出来），没下的「下载图片」，「导出图片 ▸ WebP / PNG」（和看大图里右上角那颗一样），
// 下好的「删除已下载的图片」（下载与导出第 03 张，media-files 写）；动图是「下载动图」「导出动图」。
// 原网站已经拿不到了的只有「看大图」（翻到它是那张替换图，没有图可存）。导的时候拿不到了，提示条照旧说「原图已不可访问」。
// 只在备份里的（备份整理第 10 张）：「看大图」下面一项「从备份恢复」（media-files 照开着的详情那份判）。
import type { DetailMedium, Post, Shell } from '../../bridge';
import { downloadFile, imageFileEntries, removeFile, restoreEntries } from '../../media-files';
import type { MenuEntry } from '../../parts';
import { pictureEntries, readAlready } from '../../picture-text';
import { formatEntries, saveImage } from './saveImage';
import { articleFrom, postFrom, type ViewFrom, type ViewImage } from './viewerModel';
import { viewImages } from './viewerStore';

/** 详情里没有换图这回事：拿不到了提示条说一声就够了 */
const stay = () => {};

/** 一组图里第 index 张上的几项；from 是点的那张（看大图从它放大出来） */
export function imageEntries(shell: Shell, { images, index }: ViewFrom, from: HTMLElement | null): MenuEntry[] {
  const image = images[index];
  if (!image) return [];
  return [{ label: '查看大图', icon: 'expand', onSelect: () => viewImages(images, index, from) }, ...imageFileRows(shell, image)];
}

/** 除了「查看大图」的那几项：图片页放大看着时已经是大图了 */
export function imageFileRows(shell: Shell, image: ViewImage): MenuEntry[] {
  const restore = restoreEntries(image.file?.item ?? image.original, { image: image.file?.name });
  if (image.src === null) return restore;
  const exporting: MenuEntry = image.clip
    ? { label: '导出动图', icon: 'export', onSelect: () => void saveImage(shell, image, 'mp4', stay) }
    : { label: '导出图片', icon: 'export', submenu: formatEntries(shell, image, stay) };
  const { file } = image;
  const name = image.clip ? '动图' : '图片';
  const run = { download: () => file && void downloadFile(shell, file, name), remove: () => file && void removeFile(shell, file, name) };
  // 识别、复制图里的字：认得出是哪一条的哪个文件才有（自己拖进来的图就是那一条），动图不认；图只在备份里的，认过的才有
  const at = file ? { item: file.item, file: file.name } : image.original === undefined ? null : { item: image.original };
  const words = at && !image.clip && (!restore.length || readAlready(shell, at)) ? pictureEntries(shell, at) : [];
  return [...restore, ...words, ...imageFileEntries(image.clip ? 'clip' : 'image', file?.state ?? null, run, exporting)];
}

/** 推文自己的第 media 张（视频、在下的、没下成的没有这几项）；item 是详情开着的那一条收藏，认文件用 */
export function postImageEntries(shell: Shell, post: Post, media: number, from: HTMLElement | null, item?: number): MenuEntry[] {
  const start = postFrom(post, media, item);
  return start ? imageEntries(shell, start, from) : [];
}

/** 推文里长文的封面、插图 */
export function articleImageEntries(shell: Shell, post: Post, medium: DetailMedium, from: HTMLElement | null, item?: number): MenuEntry[] {
  const start = articleFrom(post, medium, item);
  return start ? imageEntries(shell, start, from) : [];
}
