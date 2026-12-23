// 看大图里存原尺寸图片（第 1 段第 20 张工单）：网页叫外框把资料库里那张原图存进「下载」（外框的 BridgeMessage save）。
// 外框只认资料库里的原图（himind://files/item/…，和拖进来的 himind://files/local/…），存好了回 {path}：存成的完整路径；「在访达中显示」就拿这个路径叫外框（reveal saved）。
// 格式和样例对着（app/Tests/Samples/WindowMessages.json 的 webToShell.save、webToShell.revealSaved、saved）。

/** 存成什么：WebP 原样拷一份（体积小），PNG 由外框转（到处都能用）；动图是 MP4，原样拷一份（待定第 42 张）；
 *  original 只给拖进来的图片：原件照原样拷（电脑上的文件第 05 张） */
export type ImageFormat = 'webp' | 'png' | 'mp4' | 'original';

/** 存出来的名字最长几个字（外框 BridgeMessage.maxName 一样） */
export const MAX_SAVE_NAME = 200;

/** 外框回的 {path}：完整路径；读不懂是 null */
export function parseSaved(body: unknown): { path: string } | null {
  if (typeof body !== 'object' || body === null) return null;
  const path = (body as { path?: unknown }).path;
  return typeof path === 'string' && path.startsWith('/') ? { path } : null;
}
