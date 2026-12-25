// 检查服务摆着的文件（web/checks/browserCheck.sh 照这里的位置摆）：新原型的编造数据在 /新原型/，假原版在 /pages/（web/checks/pages/）。
// 从 fakeShell.ts 拆出来。

/** 读新原型的一份编造数据（它们是普通脚本，读进来挂在 window 上） */
export function loadScript(path: string): Promise<void> {
  return new Promise((resolve, reject) => {
    const script = document.createElement('script');
    script.src = new URL(path, document.baseURI).href;
    script.onload = () => resolve();
    script.onerror = () => reject(new Error(`假外框读不到新原型的编造数据：${script.src}`));
    document.head.append(script);
  });
}

/** 公众号原版（公众号这条线第 03 张）、普通网页的原版（网页这条线第 03 张）：检查里各摆着一份假的，每篇都指向它，带着是哪一篇 */
export const fakePageAddress = (id: number, web: boolean) => new URL(`../pages/${web ? 'web-original' : 'original'}.html?item=${id}`, location.href).href;

/** 会动的网页（网页这条线第 09 张）：检查里都指向同一份假网页，自己动、收得到按键 */
export const fakeLiveAddress = (address: string) => new URL(`../pages/web-live.html?at=${encodeURIComponent(address)}`, location.href).href;

/** YouTube 的中转页（YouTube这条线第 05 张）：检查里摆着一份假的（不连 YouTube，照真中转页说话），每个 YouTube 视频都指向它 */
export const fakeYouTubeEmbed = (video: string) => new URL(`../pages/youtube-relay.html?v=${encodeURIComponent(video)}`, location.href).href;

/** 哔哩哔哩官方的播放器（哔哩哔哩这条线第 07 张）：检查里摆着一份假的，画着叫它放什么 */
export const fakeBiliPlayer = (address: string) => new URL(`../pages/bili-player.html${new URL(address).search}`, location.href).href;

/** 假原版里的图摆在它旁边的「图片」文件夹里，窗口原样读得到；别处的不认 */
export const fakePageImage = (_id: number, src: string) => (src.startsWith(new URL('../pages/图片/', location.href).href) ? src : null);
