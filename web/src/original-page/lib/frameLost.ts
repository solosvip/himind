// 原版里只在备份里的图（待定第 154 张，用户在小样里选了「每张图上一颗从备份恢复」）：只给框里那一段（frame.ts、webPage.ts）用，
// 它单独打包，这里不引用窗口那边的文件。外面说哪几张（放图的文件夹里的名字：公众号是「图片」，后台的 SavedArticle.backup.images；
// 普通网页是「原版」，backup.pages，网页这条线第 06 张），
// 其中原版里写着原地址的（在 himind 里删了已下载的，原版改回了原地址）是哪个地址（SavedArticle.links）。
// 这几张打不开时（本机文件丢了、原网站也没了），img 留在原处看不见，照原图的宽和比例占好位置（不跳版），框里说出每张现在在哪一块，
// 外面在那一块上画替换图（「本机文件已丢失」加一颗「从备份恢复」，和推文详情同一个零件）；原网站还打得开的照常显示（和推文详情一样）。
// 外面再说时不在名单里的（取回来了）换成本机那张再要一次，载入了才放回原样、说一回在哪（外面这时才拿掉替换图）：
// 取回来那一下不露空白，窗口也凭这个知道图真的回来了；还是打不开的照旧占位。

/** 公众号原版放图的文件夹；普通网页的是「原版/」 */
const PICTURES = '图片/';
/** 普通网页里没说自己多大的图，丢了按这个高宽比占（横图，网页里最常见） */
const PAGE_RATIO = 9 / 16;

/** 占着位置时记下原来的 style（放回去用），也是「这张在占位」的记号：点它不看大图（这时地址换成了透明小图，是哪一张记在 NAME_MARK） */
export const LOST_MARK = 'data-himind-lost';
/** 占位的那张是「图片」里的哪一个 */
const NAME_MARK = 'data-himind-name';
/** 正在取回来的：名单里没了，图重新要着；载入以前照旧占位、外面照旧盖着 */
const BACK_MARK = 'data-himind-back';
/** 占位时换上的一张透明小图（写在网页里的，原版的规定放行）：打不开的图浏览器当一块空内容排，和真图对齐基线的方式不同，
 *  一行里的小图标会矮几个像素；换成一张真图，排起来和原来那张一样，只是看不见 */
const BLANK = 'data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';
/** 显示出来窄于这么宽（像素）当没有宽：打不开的图只剩一个小方块，照原图的宽（data-w）或整栏宽占 */
const MIN_WIDTH = 80;
/** 高宽比读不到时照 3:4（竖图，公众号里最常见的手机截图、海报比这还高，宁可占高一点） */
const FALLBACK_RATIO = 4 / 3;
/** 一篇最多认这么多个名字、原地址，名字、地址最长这么长（再多再长当漏网的东西不理） */
const MAX_NAMES = 1000;
const MAX_NAME = 255;
const MAX_LINK = 2048;

/** 外面说的：哪几张只在备份里，其中写着原地址的是哪个地址（名字 → 原地址） */
export interface LostList {
  names: string[];
  links: Record<string, string>;
}

/** 一张图在「图片」文件夹里的名字；不是那个文件夹里的（原地址、别处的）是 null。folder 是「图片/」照原版地址解析出来的整个地址 */
export function lostName(src: string, folder: string): string | null {
  if (!src.startsWith(folder)) return null;
  const rest = src.slice(folder.length).split(/[?#]/)[0] ?? '';
  try {
    const name = decodeURIComponent(rest);
    return name && !name.includes('/') ? name : null;
  } catch {
    return null;
  }
}

/** 占位的高宽比（高 ÷ 宽）：微信记在 data-ratio；没有看 width、height 两项；都没有照 3:4 */
export function lostRatio(attrs: { ratio: string | null; width: string | null; height: string | null }): number {
  const ratio = Number(attrs.ratio);
  if (Number.isFinite(ratio) && ratio > 0) return ratio;
  const width = Number(attrs.width), height = Number(attrs.height);
  return width > 0 && height > 0 ? height / width : FALLBACK_RATIO;
}

const nameText = (one: unknown): one is string => typeof one === 'string' && one.length > 0 && one.length <= MAX_NAME;

/** 外面说的名单：读不懂是 null */
export function lostList(names: unknown, links: unknown): LostList | null {
  if (!Array.isArray(names) || names.length > MAX_NAMES || !names.every(nameText)) return null;
  if (typeof links !== 'object' || links === null || Array.isArray(links)) return null;
  const pairs = Object.entries(links);
  if (pairs.length > MAX_NAMES || !pairs.every(([name, url]) => nameText(name) && typeof url === 'string' && url.length <= MAX_LINK)) return null;
  return { names, links: Object.fromEntries(pairs) as Record<string, string> };
}

type Box = { left: number; top: number; width: number; height: number };

/** 打不开了（下完了、一个像素都没有）；还在下的不算 */
const broken = (img: HTMLImageElement) => !!img.getAttribute('src') && img.complete && img.naturalWidth === 0;

/** 正文里的图照外面说的名单占位、放回去。images 是正文里现在有哪些图，column 是正文那一栏多宽，told 是占位的有变化（要再说一回在哪），
 *  dir 是放这些图的文件夹（默认公众号的「图片/」） */
export function lostImages(images: () => HTMLImageElement[], column: () => number, told: () => void, dir: string = PICTURES) {
  const folder = () => new URL(dir, location.href).href;
  const stay = (img: HTMLImageElement, name: string) => (dir === PICTURES ? hold(img, name, column()) : holdInPage(img, name, column(), told));
  let names = new Set<string>();
  let links = new Map<string, string>();
  const watched = new WeakSet<HTMLImageElement>();

  /** 名单里的哪一张：本机「图片」里的照名字认，写着原地址的照原地址认；不在名单里是 null */
  const nameOf = (img: HTMLImageElement): string | null => {
    const local = lostName(img.getAttribute('src') ? img.src : '', folder());
    if (local !== null) return names.has(local) ? local : null;
    return links.get(img.getAttribute('src') ?? '') ?? links.get(img.src) ?? null;
  };

  /** 名单里的、打不开了的占位；还在下的等它打不开了再占 */
  function watch(img: HTMLImageElement): void {
    const name = nameOf(img);
    if (name === null) return;
    if (broken(img)) return stay(img, name);
    if (watched.has(img)) return;
    watched.add(img);
    img.addEventListener('error', () => {
      const now = img.hasAttribute(LOST_MARK) ? null : nameOf(img);
      if (now === null || !broken(img)) return;
      stay(img, now);
      told();
    });
  }

  function update(list: LostList): void {
    names = new Set(list.names);
    links = new Map(Object.entries(list.links).filter(([name]) => names.has(name)).map(([name, url]) => [url, name]));
    for (const img of images()) {
      if (!img.hasAttribute(LOST_MARK)) watch(img);
      else if (!names.has(img.getAttribute(NAME_MARK) ?? '') && !img.hasAttribute(BACK_MARK)) fetchBack(img, told, dir);
    }
  }

  return { update };
}

function hold(img: HTMLImageElement, name: string, column: number): void {
  const shown = img.getBoundingClientRect().width;
  img.setAttribute(LOST_MARK, img.getAttribute('style') ?? '');
  img.setAttribute(NAME_MARK, name);
  const ratio = lostRatio({ ratio: img.getAttribute('data-ratio'), width: img.getAttribute('width'), height: img.getAttribute('height') });
  if (shown < MIN_WIDTH) img.style.setProperty('width', `${Math.min(Number(img.getAttribute('data-w')) || column, column)}px`, 'important');
  img.style.setProperty('height', 'auto', 'important');
  img.style.setProperty('aspect-ratio', `1 / ${ratio}`, 'important');
  img.style.setProperty('visibility', 'hidden', 'important');
  img.setAttribute('src', BLANK);
}

/** 普通网页的图：网页自己给了大小（样式、width/height）就照它占；没给的（靠原图撑开的）打不开只剩一个点，照外面那层的宽占一张横图，
 *  不然替换图和「从备份恢复」没处放。换上的透明小图是 1×1，载入后还这么小就是没给大小 */
function holdInPage(img: HTMLImageElement, name: string, column: number, told: () => void): void {
  // 打不开的那一下框里那一段先藏了它（webPage.ts 的 hideBroken）：记原样时不带上，取回来才看得见
  if (img.style.getPropertyPriority('visibility') === 'important') img.style.removeProperty('visibility');
  img.setAttribute(LOST_MARK, img.getAttribute('style') ?? '');
  img.setAttribute(NAME_MARK, name);
  img.style.setProperty('visibility', 'hidden', 'important');
  img.addEventListener(
    'load',
    () => {
      const box = img.getBoundingClientRect();
      if (img.hasAttribute(LOST_MARK) && (box.width <= 2 || box.height <= 2)) {
        img.style.setProperty('width', `${Math.min(img.parentElement?.clientWidth || column, column)}px`, 'important');
        img.style.setProperty('height', 'auto', 'important');
        img.style.setProperty('aspect-ratio', `1 / ${PAGE_RATIO}`, 'important');
      }
      told();
    },
    { once: true },
  );
  img.setAttribute('src', BLANK);
}

/** 取回来了：先拿一张不在页面里的图要一回，要得到才把占位的那张换成本机「图片」里的（原来写着原地址的也换），载入了放回原来的样子。
 *  要不到的照旧占位，碰都不碰它：打不开的图和占位的排得不一样高，哪怕只一瞬，下面的字也跟着跳一下（待定第 237 张）。名单再变时再试 */
function fetchBack(img: HTMLImageElement, told: () => void, dir: string): void {
  const name = img.getAttribute(NAME_MARK);
  if (name === null) return;
  const src = `${dir}${encodeURIComponent(name)}`;
  const probe = new Image();
  const heard = new AbortController();
  const once = { signal: heard.signal };
  img.setAttribute(BACK_MARK, '');
  probe.addEventListener('error', () => settle(false), once);
  probe.addEventListener(
    'load',
    () => {
      img.addEventListener('load', () => settle(true), once);
      img.addEventListener('error', () => settle(false), once);
      img.setAttribute('src', src);
    },
    once,
  );
  probe.src = src;

  function settle(back: boolean): void {
    heard.abort();
    img.removeAttribute(BACK_MARK);
    if (!back) {
      if (img.getAttribute('src') !== BLANK) img.setAttribute('src', BLANK);
      return;
    }
    const style = img.getAttribute(LOST_MARK);
    img.removeAttribute(LOST_MARK);
    img.removeAttribute(NAME_MARK);
    if (style) img.setAttribute('style', style);
    else img.removeAttribute('style');
    told();
  }
}

/** 现在占位的每一张在框里哪一块（框不滚动，看得见的位置就是在页面里的位置） */
export function lostBoxes(images: readonly HTMLImageElement[]): { name: string; box: Box }[] {
  return images.flatMap((img) => {
    const name = img.hasAttribute(LOST_MARK) ? img.getAttribute(NAME_MARK) : null;
    if (name === null) return [];
    const { left, top, width, height } = img.getBoundingClientRect();
    return [{ name, box: { left: left + window.scrollX, top: top + window.scrollY, width, height } }];
  });
}
