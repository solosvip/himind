// 看大图里只算数、不碰页面的那几样（第 1 段第 20 张工单），好单独测：
// 一条推文里哪几张能看大图、翻一张到哪、到头了没有，存出来的图叫什么。
// X 的长文（待定第 42 张）：封面和正文里的插图算一组，点哪张从哪张开始，前后翻。
import type { Article, DetailMedium, PictureWords, Post } from '../../bridge';
import type { FileState } from '../../media-files';

/** 看大图里的一张 */
export interface ViewImage {
  /** 窗口能读的原图地址（himind://files/item/…；不下载的是原网站的，媒体下载第 01 张）；null 是原网站已经拿不到了，画替换图 */
  src: string | null;
  /** 从原网站看的：打不开画「原图已不可访问」，存不了原尺寸图（导出是媒体下载第 04 张）；不写是本机存的 */
  remote?: boolean;
  /** 没有地址时替换图上写什么；不写是「原图已不可访问」（没下载、原地址过了期的写「未下载，原地址已失效」，Instagram这条线第 04 张） */
  lost?: string;
  /** 原图多大（不知道是 0，等图下好了照图本身的算） */
  width: number;
  height: number;
  /** 存出来叫什么（不带扩展名）：「@账号 发布日期 第几张」 */
  name: string;
  /** 动图（X 的动图是循环播的短视频，src 是 MP4）：看大图里照样循环播，存成 MP4（待定第 42 张） */
  clip?: true;
  /** 资料库里哪一条的哪个文件、现在下没下（下载与导出第 03 张）：看大图右上角的「下载」、右键的「下载图片」「删除已下载的图片」照它。
   *  没有是认不出是哪个文件的（公众号原版里的图），只能导出 */
  file?: { item: number; name: string; state: FileState };
  /** 电脑上拖进来、原件只在备份里的那一张（没有 file：本机原件没有下载、删除可言）：「从备份恢复」照这一条 */
  original?: number;
  /** 图里认出来的字；没认过的没有 */
  words?: PictureWords;
}

/** 能看大图的图片和动图：下好了的、不下载从原网站看的，和原网站已经拿不到了的（翻到它是那张替换图，规格故事 20）。
 *  动图在详情里原地循环放，点了也放大来看（待定第 42 张）；视频去 X 上看，在下的、没下成的还没有图，都不进来 */
export const canView = (one: DetailMedium) =>
  (one.kind === 'image' || one.kind === 'clip') && (((one.state === 'done' || one.state === 'remote') && one.src !== null) || one.state === 'gone');

/** 一条推文里能看大图的那几张，和它们在 post.media 里排第几；item 是详情开着的那一条收藏（推文串、评论里的图也存在它名下） */
export function imagesOf(post: Post, item?: number): { images: ViewImage[]; at: number[] } {
  return imagesIn(post.media, post.authorHandle, post.publishedAt, item);
}

/** 一组媒体里能看大图的那几张，和它们在这一组里排第几；存的名字照发的人和日子起 */
export function imagesIn(media: readonly DetailMedium[], handle: string, publishedAt: Date | null, item?: number): { images: ViewImage[]; at: number[] } {
  const at = media.flatMap((one, n) => (canView(one) ? [n] : []));
  const images = at.map((n, k) => {
    const one = media[n]!;
    const image: ViewImage = {
      src: one.state === 'gone' ? null : one.src,
      remote: one.state === 'remote',
      width: one.width,
      height: one.height,
      name: saveName(handle, publishedAt, k + 1, at.length),
      ...(item !== undefined && one.file !== null ? { file: { item, name: one.file, state: one.state } } : {}),
    };
    return one.kind === 'clip' ? { ...image, clip: true as const } : { ...image, ...(one.words && { words: one.words }) };
  });
  return { images, at };
}

/** 看一组图从哪张开始 */
export interface ViewFrom {
  images: ViewImage[];
  index: number;
}

/** 一条推文从 post.media 里的第 media 张开始看；那张不能看大图（视频、在下的）是 null */
export function postFrom(post: Post, media: number, item?: number): ViewFrom | null {
  const { images, at } = imagesOf(post, item);
  const index = at.indexOf(media);
  return index >= 0 ? { images, index } : null;
}

/** 一条推文里的长文从点的那张（封面或插图）开始看，长文里的图一张张翻 */
export function articleFrom(post: Post, medium: DetailMedium, item?: number): ViewFrom | null {
  if (!post.article) return null;
  const media = articleMedia(post.article);
  const { images, at } = imagesIn(media, post.authorHandle, post.publishedAt, item);
  const index = at.indexOf(media.indexOf(medium));
  return index >= 0 ? { images, index } : null;
}

/** 长文里的图按出现的先后排：封面，再是正文里一张张插图 */
export function articleMedia(article: Article): DetailMedium[] {
  const inline = article.blocks.flatMap((block) => (block.kind === 'media' ? [block.medium] : []));
  return article.cover ? [article.cover, ...inline] : inline;
}

/** 存出来的名字：「@amu_tools 2026-10-22 2」；只有一张不写第几张，不知道哪天发的不写日期，不知道谁发的写 nobody（图片、视频） */
export function saveName(handle: string, publishedAt: Date | null, n: number, total: number, nobody = '图片'): string {
  const parts = [handle ? `@${handle}` : nobody];
  if (publishedAt) parts.push(dayOf(publishedAt));
  if (total > 1) parts.push(String(n));
  return parts.join(' ');
}

/** 本地的年-月-日（和资料库里收藏文件夹名字的写法一样） */
function dayOf(at: Date): string {
  const two = (n: number) => String(n).padStart(2, '0');
  return `${at.getFullYear()}-${two(at.getMonth() + 1)}-${two(at.getDate())}`;
}

/** 往前（-1）往后（1）翻一张到第几张；到头了不动，是 null（不绕回第一张） */
export function stepTo(index: number, delta: -1 | 1, count: number): number | null {
  const next = index + delta;
  return next < 0 || next >= count ? null : next;
}

/** 页面上的一块（DOMRect 的那几项；小测试里没有 DOMRect） */
export type Box = Pick<DOMRect, 'left' | 'top' | 'width' | 'height'>;

/** 点的那张在哪：页面上的那个元素；碰不到元素的（公众号原版的框里，第 03 张）给它在窗口里的那一块 */
export type ViewFromPlace = HTMLElement | Box;

/** 看大图里的那张从 from（缩略图那一块）放大出来、缩回去时，开头那一帧怎么摆：挪到 from 正中、缩成 from 那么宽 */
export function zoomFrom(from: Box, to: Box): string {
  const dx = from.left + from.width / 2 - (to.left + to.width / 2);
  const dy = from.top + from.height / 2 - (to.top + to.height / 2);
  return `translate(${Math.round(dx)}px, ${Math.round(dy)}px) scale(${to.width ? from.width / to.width : 1})`;
}
