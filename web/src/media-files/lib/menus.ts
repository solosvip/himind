// 整条、几条的「下载」「删除已下载的」「导出 ▸」怎么写（规格「菜单写法」，2026-12-01 和用户定、小样用户看过）：只算写什么，不碰页面和后台，好单独测。
// 下载＝存进资料库；导出＝存到电脑上的其他位置，资料库一点不改。没下的写「下载…」，下好的有「删除已下载的…」（改回从原网站看），
// 一部分下了一部分没下两项都有；都在排着、正在下的写「正在下载」点不了。「导出」任何时候都有：资料库里没有的直接从原网站取。
// 一条写「全部」（图上、视频上的右键菜单里还有那一张的「下载图片」，两项不重名），几条写「N 条的」。
// 菜单的字不带省略号（和别的菜单一样，导出时要不要选放哪也一样）。
import type { ItemExportFormat, MediaFiles } from '../../bridge';
import type { IconName } from '../../icons';
import type { MenuEntry } from '../../parts';
import { STANDARD_LINES, tierName } from './exportTiers';
import type { FileState } from './oneFile';

export interface ItemFileRun {
  download(): void;
  remove(): void;
  /** lines：「导出 ▸ 视频 ▸」下一级挑的几 p（YouTube 视频，YouTube这条线第 10 张） */
  export(format: ItemExportFormat, lines?: number): void;
}

/** 「图片」「视频」「图片和视频」 */
export const kindsText = (images: number, videos: number) => (images && videos ? '图片和视频' : videos ? '视频' : '图片');

/** 选着的是电脑上拖进来的：导出里那一项导原件，写什么、画什么图标 */
export interface Originals {
  label: string;
  icon: IconName;
}

const EXPORTS: readonly { format: ItemExportFormat; label: string; icon: IconName }[] = [
  { format: 'media', label: '图片和视频', icon: 'image' },
  { format: 'markdown', label: 'MD 文档', icon: 'doc' },
  { format: 'html', label: 'HTML 网页', icon: 'globe' },
];

/** 还没下的（没下的、没下成的）、排着的、存好的、导得出来的（原网站还拿得到的，和导出时才现下的 YouTube 视频）各几个 */
export function fileTally({ images, videos }: MediaFiles) {
  const of = (kind: 'images' | 'videos') => {
    const one = kind === 'images' ? images : videos;
    const all = one.remote + one.failed + one.waiting + one.done + one.exportOnly;
    return { missing: one.remote + one.failed, waiting: one.waiting, done: one.done, all };
  };
  return { images: of('images'), videos: of('videos') };
}

/** 整条、几条的那几项；count 是选着几条。change 是 false（废纸篓里的）只有导出：不往资料库里下、也不删。
 *  tiers 不空（exportTiers：选着的全是 YouTube 视频）时「视频」那一项有下一级，列几档、挑哪档导哪档，要转格式的那几档右边写一句。
 *  originals：选着的有电脑上拖进来的、别的没有图片视频可导时，导原件那一项写它（「视频」「图片」「文件」） */
export function itemFileEntries(
  files: MediaFiles, count: number, run: ItemFileRun, change = true, tiers: readonly number[] = [], originals?: Originals,
): MenuEntry[] {
  const { images, videos } = fileTally(files);
  const many = count > 1;
  const download: MenuEntry[] =
    images.missing + videos.missing > 0
      ? [{ label: `下载${many ? ` ${count} 条的` : '全部'}${kindsText(images.missing, videos.missing)}`, icon: 'download', onSelect: run.download }]
      : images.waiting + videos.waiting > 0
        ? [{ label: '正在下载', icon: 'download', disabled: true }]
        : [];
  const removing = kindsText(images.done, videos.done);
  const remove: MenuEntry[] =
    images.done + videos.done > 0
      ? [{ label: many ? `删除 ${count} 条已下载的${removing}` : `删除全部已下载的${removing}`, icon: 'trash', onSelect: run.remove }]
      : [];
  const media = images.all + videos.all > 0;
  const exports = EXPORTS.filter((one) => one.format !== 'media' || media || originals).map(({ format, label, icon }): MenuEntry => {
    if (format !== 'media') return { label, icon, onSelect: () => run.export(format) };
    if (!media && originals) return { ...originals, onSelect: () => run.export(format) };
    return tiers.length > 0 && images.all === 0
      ? { label: kindsText(images.all, videos.all), icon, submenu: tierEntries(tiers, run) }
      : { label: kindsText(images.all, videos.all), icon, onSelect: () => run.export(format) };
  });
  const exporting: MenuEntry = { label: many ? `导出 ${count} 条` : '导出', icon: 'export', submenu: exports };
  return change ? [...download, ...remove, exporting] : [exporting];
}

/** 「导出 ▸ 视频 ▸」下一级：一档一项，1080p 以上写「要转格式」（慢，YouTube这条线第 10 张） */
const tierEntries = (tiers: readonly number[], run: ItemFileRun): MenuEntry[] =>
  tiers.map((lines) => ({
    label: tierName(lines),
    ...(lines > STANDARD_LINES ? { value: '要转格式' } : {}),
    onSelect: () => run.export('media', lines),
  }));

export interface OneFileRun {
  download(): void;
  remove(): void;
}

/** 一张图、一个动图上的（详情里右键、看大图）：下载图片（排着、正在下的写「正在下载」点不了）、导出那一项（exporting，导出放哪由看图那边管）、
 *  下好的多「删除已下载的图片」。state 是 null：认不出是资料库里哪个文件的（公众号原版里的图这些），只有导出 */
export function imageFileEntries(kind: 'image' | 'clip', state: FileState | null, run: OneFileRun, exporting: MenuEntry): MenuEntry[] {
  if (state === null || state === 'gone') return state === null ? [exporting] : [];
  const name = kind === 'clip' ? '动图' : '图片';
  const download: MenuEntry[] =
    state === 'done'
      ? []
      : [state === 'pending' ? { label: '正在下载', icon: 'download', disabled: true } : { label: `下载${name}`, icon: 'download', onSelect: run.download }];
  const remove: MenuEntry[] = state === 'done' ? [{ label: `删除已下载的${name}`, icon: 'trash', onSelect: run.remove }] : [];
  return [...download, exporting, ...remove];
}

/** 只有一档的视频（公众号原版里的，公众号这条线第 23 张）上的，和图片的排法一样：下载视频（排着、正在下的写「正在下载」点不了）、
 *  导出视频（存到电脑上的其他位置）、下好的「删除已下载的视频」（在最后，免得顺手点到）；原网站已经没有了的什么都没有。
 *  withIcon：右键菜单里带图标，播放器「⋯」里不带 */
export function videoFileEntries(state: FileState, run: OneFileRun & { exportTo(): void }, withIcon: boolean): MenuEntry[] {
  const icon = (name: 'download' | 'export') => (withIcon ? { icon: name } : {});
  if (state === 'gone') return [];
  const download: MenuEntry[] =
    state === 'done'
      ? []
      : [state === 'pending' ? { label: '正在下载', ...icon('download'), disabled: true } : { label: '下载视频', ...icon('download'), onSelect: run.download }];
  return [...download, { label: '导出视频', ...icon('export'), onSelect: run.exportTo }, ...videoRemoveEntries(state, run.remove, withIcon)];
}

/** 视频上的「删除已下载的视频」（存好了才有）；withIcon：右键菜单里带图标，播放器「⋯」里不带 */
export const videoRemoveEntries = (state: FileState, remove: () => void, withIcon: boolean): MenuEntry[] =>
  state === 'done' ? [{ label: '删除已下载的视频', ...(withIcon ? { icon: 'trash' as const } : {}), onSelect: remove }] : [];
