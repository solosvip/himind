// 公众号原版里的图（公众号这条线第 03 张）在窗口里该读哪一张：原版里写的是 himind://page/<编号>/图片/<n>.webp
// （外框照资料库里这一条的图转给框，外框 PageFile），看大图、存原尺寸图片要的是资料库里同一张的地址
// himind://files/item/<编号>/<n>.webp（外框 ListImage 认的写法：编号和文件名都是大于 0 的数字）。
// 不是这一篇原版里存下的图（别的编号、别的文件夹、不是 .webp、带查询、带端口用户名）一律是 null。

const FOLDER = encodeURIComponent('图片');

export function pageImageFile(id: number, src: string): string | null {
  if (!Number.isSafeInteger(id) || id <= 0) return null;
  let url: URL;
  try {
    url = new URL(src);
  } catch {
    return null;
  }
  if (url.protocol !== 'himind:' || url.host !== 'page' || url.username || url.password || url.port || url.search || url.hash) return null;
  const prefix = `/${id}/${FOLDER}/`;
  if (!url.pathname.startsWith(prefix)) return null;
  const name = url.pathname.slice(prefix.length);
  const number = /^(\d+)\.webp$/.exec(name);
  return number && Number(number[1]) > 0 ? `himind://files/item/${id}/${name}` : null;
}
