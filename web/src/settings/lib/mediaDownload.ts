// 「下载媒体」那一组要算的（媒体下载第 01 张；图片、视频分开勾是待定第 59 张）：现在下不下图片、说明怎么写、勾哪一样。
// 和后台 Library+MediaDownload 的规矩一样：真正下载要总开关开着、这个来源勾着这一样、这个来源能下这一样。
import type { MediaChoice, MediaDownload, MediaSource, Settings } from '../../bridge';

/** 图片（动图、文章插图、视频封面跟着图片）、视频：一个来源各一个勾 */
export type MediaKind = keyof MediaChoice;
export const MEDIA_KINDS: readonly { kind: MediaKind; name: string }[] = [
  { kind: 'images', name: '图片' },
  { kind: 'videos', name: '视频' },
];

/** 开关的说明：不下的代价、下视频大约多大（规格用户故事 7） */
export const MEDIA_NOTE =
  '不下载时仅记录原地址，查看时从原网站获取；原网站已删除或没有网络时无法查看，语义搜索也无法搜索其中的画面。视频（720p）每分钟约 17 MB；不下载视频时，视频转写仍可使用。视频封面和动图随图片下载，头像始终保存。';

/** 现在有没有哪个来源在下图片（图片清晰度滑块用不用得上） */
export const downloadsImages = (settings: Pick<Settings, 'mediaDownload' | 'mediaSources'>) =>
  downloadingChoice(settings.mediaDownload, settings.mediaSources).images.length > 0;

/** 勾上、去掉一个来源的一样 */
export function ticking(setting: MediaDownload, id: string, kind: MediaKind): MediaDownload {
  const now = setting[kind];
  return { ...setting, [kind]: now.includes(id) ? now.filter((one) => one !== id) : [...now, id] };
}

/** 来源那一行右边的小字：有一样下不了时说一声（公众号的视频能勾了，公众号这条线第 23 张；以前那句「视频点了现取，不下载」用户说不要） */
export function sourceNote(source: MediaSource): string | null {
  // 视频在线放的（YouTube）：没什么可勾的，写清楚视频为什么不下
  if (source.online === true && !source.videos) return '视频不下载，在线放';
  if (!source.images && !source.videos) return '暂不支持';
  if (!source.videos) return '暂不支持视频';
  if (!source.images) return '暂不支持图片';
  return null;
}

/** 现在在下的那几样：总开关开着、勾着、能下的（第 02 张：打开时问补不补、关掉时问删不删，都照它前后比） */
export function downloadingChoice(setting: MediaDownload, sources: readonly MediaSource[]): MediaChoice {
  const of = (kind: MediaKind) => (setting.enabled ? sources.filter((one) => one[kind] && setting[kind].includes(one.id)).map((one) => one.id) : []);
  return { images: of('images'), videos: of('videos') };
}

export const isEmptyChoice = ({ images, videos }: MediaChoice) => images.length === 0 && videos.length === 0;

/** 改了以后哪几样开始下了（问补不补）、哪几样不下了（问已经下好的删不删） */
export function changedChoice(before: MediaDownload, after: MediaDownload, sources: readonly MediaSource[]) {
  const was = downloadingChoice(before, sources);
  const now = downloadingChoice(after, sources);
  const minus = (a: MediaChoice, b: MediaChoice): MediaChoice => ({
    images: a.images.filter((id) => !b.images.includes(id)), videos: a.videos.filter((id) => !b.videos.includes(id)),
  });
  return { gained: minus(now, was), lost: minus(was, now) };
}

/** 问补不补、删不删时怎么叫这几样：「图片」「视频」「图片和视频」 */
export function kindsText({ images, videos }: MediaChoice): string {
  if (images.length && videos.length) return '图片和视频';
  return images.length ? '图片' : '视频';
}
