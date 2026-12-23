// 原版里迟迟不到的样式表先不等（2026-12-09）。原版照微信的网页把样式表都写在 <head> 里：样式表都有了结果才画，没有之前框里一片空白
// （苹果的内核里实测：框里这一段报原版多高用的下一帧要 5 秒才来，来了也还是空白）。平时一两百毫秒就到，himind 载过的存在本机（微信让存一年）；
// 可微信的服务器对没人要过的样式表，头一回要等 8 秒才回「没有」，过一会儿再要就有了（那天一篇文章 22 个里 5 个这样），整页就空白 8 秒。
// 等 SHEET_WAIT_MS 还没到的，原地换成一个先不挡着画的（media 先写成 print，照样在下）：原版照已经到了的样式先画出来；
// 它到了再把 media 改回原来的，样式照原来的先后用上（换在同一个位置，谁盖过谁不变）；没要到的就一直不用。

/** 样式表最多等多久，就先照已经到了的画 */
export const SHEET_WAIT_MS = 1500;

/** 还没到的样式表换成先不挡着画的（苹果的内核里样式表载成了才有 sheet） */
export function stopWaitingForSheets(doc: Document): void {
  for (const link of [...doc.querySelectorAll<HTMLLinkElement>('link[rel~="stylesheet"]')]) {
    if (link.sheet) continue;
    const media = link.media || 'all';
    const late = link.cloneNode() as HTMLLinkElement;
    late.media = 'print';
    late.addEventListener('load', () => (late.media = media), { once: true });
    link.replaceWith(late);
  }
}
