// 原版框里 himind 自己跑的一小段（公众号这条线第 03 张）。单独打包成 page-frame.js（vite.config.ts），
// 外框把它放进装原版的框、和原版隔开的环境里跑（外框 WebController 的 pageFrame）；原版自带的规定不许原版自己跑程序，这一段不受它管。
// 只做这几件事，只经 postMessage 跟外面的网页说话，不改原版的字和图：
//   1. 微信的小部件里有比现在的地方宽的写死宽度时，整个照存的时候的宽度等比缩小（widgetZoom.ts）；小部件能占的宽度一变就重算
//      （框变宽变窄、原版从微信拿的样式表比这一段晚到，见 watchRoom）；
//   2. 原版多高、正文那一栏在哪告诉外面（框跟着一样高，详情整个一起滚；原版下面那块 himind 信息和正文左右对齐）；
//   3. 点小部件（视频、视频号、商品这些 himind 里动不了的）告诉外面，由它在浏览器里打开原文；
//   4. 点正文里能看大图的图（frameImages.ts）告诉外面，由它打开看大图；鼠标移到这样的图上是放大镜；
//   5. 焦点在框里时，按了归窗口的键（外面说哪几组，frameKeys.ts 定交不交）交给外面，窗口的快捷键照样灵，不用先点框外面；
//   6. 原版的样式表等了一阵还没到的先不等，照已经到了的先画出来，到了再用上（slowSheets.ts；微信那边头一回要 8 秒的，整页不空白那么久）；
//   7. 外面说哪几张图只在备份里，这几张打不开时照原图大小占好位置、看不见，说出每张在哪，外面在那儿画替换图和「从备份恢复」（frameLost.ts，待定第 154 张）；
//   8. 原版里公众号自己的视频（js_mpvedio_wrapper_wxv_…）在哪告诉外面，点了说是哪段，外面就在那一块盖上 himind 的播放器放（公众号这条线第 20 张）；
//      视频号、腾讯视频这些照旧按第 3 件去浏览器；
//   9. 从搜索结果、从知识库的一句原话点开的：照外面说的在原版的字上垫黄底，说出在哪，外面滚过去（frameMarks.ts）。
// 普通网页的原版（网页这条线第 03 张）是另一套：没有微信的小部件，要管的是钉在屏幕上的东西、比框宽的网页，在 webPage.ts；第 5、7、9 件两边一样。
import { viewable } from './frameImages';
import { frameVideoAt, frameVideoBoxes } from './frameVideos';
import { LOST_MARK, lostBoxes, lostImages } from './frameLost';
import { frameMarks } from './frameMarks';
import {
  frameHeight,
  frameImage,
  frameLost,
  frameOpen,
  frameVideo,
  frameVideos,
  parseFrameBackup,
  type FrameColumn,
} from './frameProtocol';
import { passKeys } from './passKeys';
import { SHEET_WAIT_MS, stopWaitingForSheets } from './slowSheets';
import { isWebPage, startWebPage } from './webPage';
import { widgetZoom } from './widgetZoom';

/** 插件存的时候给每个小部件记了宽度（浏览器插件 平台/公众号/整页.js） */
const WIDGET = '[data-himind-width]';
const PIXEL_WIDTH = /(?:^|;)\s*width\s*:\s*([\d.]+)px/i;
/** 会动的网页那个来源（Shared 的 LiveAddress） */
const LIVE = 'himind-live:';
/** 正文里的图 */
const IMAGES = '#js_content img';

/** 写在样式里的像素宽：小部件自己、里面的、隐藏层里的（包括小部件自己的：视频号卡片写死的宽就在它自己的隐藏层里），取最宽的 */
function fixedWidth(root: Element | ShadowRoot): number {
  let widest = 0;
  const own = root instanceof Element ? PIXEL_WIDTH.exec(root.getAttribute('style') ?? '') : null;
  if (own) widest = Number(own[1]);
  if (root instanceof Element && root.shadowRoot) widest = Math.max(widest, fixedWidth(root.shadowRoot));
  for (const element of root.querySelectorAll('*')) {
    const match = PIXEL_WIDTH.exec(element.getAttribute('style') ?? '');
    if (match) widest = Math.max(widest, Number(match[1]));
    if (element.shadowRoot) widest = Math.max(widest, fixedWidth(element.shadowRoot));
  }
  return widest;
}

function fit(): void {
  const widgets = [...document.querySelectorAll<HTMLElement>(WIDGET)];
  // 先都放回原样再量：外面那一层的宽度不受里面缩没缩影响
  for (const widget of widgets) widget.style.removeProperty('zoom');
  for (const widget of widgets) {
    const parent = widget.parentElement;
    if (!parent) continue;
    const style = getComputedStyle(parent);
    const available = parent.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight);
    const zoom = widgetZoom({ saved: Number(widget.dataset.himindWidth), available, fixed: fixedWidth(widget) });
    if (zoom < 1) widget.style.setProperty('zoom', String(zoom));
  }
}

/** 看着每个小部件外面那一层：能占的宽度（去掉左右留白）变了就重算。
 *  不只看框的宽：原版的样式表从微信那边拿，可能在这一段跑完以后才到，那时框没变、外面那一层的留白变了。
 *  只认宽度变：缩了以后外面那一层会变矮，变矮不重算，免得来回算。 */
function watchRoom(): void {
  const rooms = new Map<Element, number>();
  const watch = new ResizeObserver((entries) => {
    let changed = false;
    for (const entry of entries) {
      if (rooms.get(entry.target) === entry.contentRect.width) continue;
      rooms.set(entry.target, entry.contentRect.width);
      changed = true;
    }
    if (changed) fit();
  });
  for (const widget of document.querySelectorAll(WIDGET)) if (widget.parentElement) watch.observe(widget.parentElement);
}

/** 原版旁边「图片」文件夹里存下的（照原版自己的地址算） */
const srcOf = (img: HTMLImageElement) => img.currentSrc || img.src;
const local = (img: HTMLImageElement) => srcOf(img).startsWith(new URL('图片/', location.href).href);

function canView(img: HTMLImageElement): boolean {
  // 只在备份里、在占位的（frameLost.ts）：上面盖着替换图，不看大图
  if (img.hasAttribute(LOST_MARK)) return false;
  const box = img.getBoundingClientRect();
  return viewable({ local: local(img), linked: !!img.closest('a[href]'), inWidget: !!img.closest(WIDGET), width: box.width, height: box.height });
}

/** 点了能看大图的一张：连同这一篇里别的能看大图的，告诉外面 */
function imageMessage(img: HTMLImageElement): object {
  const all = [...document.querySelectorAll<HTMLImageElement>(IMAGES)].filter(canView);
  const { left, top, width, height } = img.getBoundingClientRect();
  const images = all.map((one) => ({ src: srcOf(one), width: one.naturalWidth, height: one.naturalHeight }));
  return frameImage(images, all.indexOf(img), { left, top, width, height });
}

/** 读到的底色是全透明的 */
const CLEAR = /^transparent$|^rgba\(.*,\s*0\)$/;

/** 原版的内容到哪为止（不用整页的高：框比内容高时整页的高就是框高，框缩不回来） */
function contentHeight(): number {
  const body = document.body;
  let bottom = 0;
  for (const child of body.children) {
    const box = child.getBoundingClientRect();
    if (box.width === 0 && box.height === 0) continue;
    bottom = Math.max(bottom, box.bottom + parseFloat(getComputedStyle(child).marginBottom || '0'));
  }
  const style = getComputedStyle(body);
  return bottom + parseFloat(style.paddingBottom) + parseFloat(style.marginBottom) + window.scrollY;
}

/** 正文那一栏（#js_content）在框里的左边和宽：原版下面那块 himind 信息照它摆，和正文、标题左右对齐。框不滚动，看得见的位置就是在页面里的位置 */
function contentColumn(): FrameColumn {
  const box = document.getElementById('js_content')!.getBoundingClientRect();
  return { left: box.left + window.scrollX, width: box.width };
}

/** 标题背后是什么颜色：从标题往外第一层有底色的（微信页面底是浅灰、正文那块是白的，取到白的）；一层都没有是 null */
function behindTitle(): string | null {
  let at: Element | null = document.getElementById('activity-name') ?? document.getElementById('js_content');
  for (; at; at = at.parentElement) {
    const color = getComputedStyle(at).backgroundColor;
    if (!CLEAR.test(color)) return color;
  }
  return null;
}

function start(): void {
  // 只管装原版的框：窗口自己的网页、别的框（PDF）都不碰
  if (window.parent === window) return;
  const say = (message: object) => window.parent.postMessage(message, '*');
  // 会动的网页（网页这条线第 09 张）：它自己排版、自己滚，这里只帮着交回它没用掉的键；它里面再嵌的框不管
  if (location.protocol === LIVE) {
    if (window.parent !== window.top) return;
    passKeys(say);
    return say(frameHeight(innerHeight, null, null));
  }
  if (isWebPage()) {
    passKeys(say);
    return startWebPage(say);
  }
  if (!document.getElementById('js_content')) return;
  // 样式表没到之前原版不画（下面报高度用的下一帧也要 5 秒才来）：等一阵还没到的先不等
  setTimeout(() => stopWaitingForSheets(document), SHEET_WAIT_MS);
  let told = '';
  let toldLost = '';
  let toldVideos = '';
  let queued = false;
  const images = () => [...document.querySelectorAll<HTMLImageElement>(IMAGES)];
  const tell = () => {
    if (queued) return;
    queued = true;
    requestAnimationFrame(() => {
      queued = false;
      const message = frameHeight(Math.ceil(contentHeight()), contentColumn(), behindTitle());
      const text = JSON.stringify(message);
      if (text !== told) say(message);
      told = text;
      // 占位的那几张在哪：高度没变、往上挪了（前面的图下好了）也要说
      const lost = frameLost(lostBoxes(images()));
      const lostText = JSON.stringify(lost);
      if (lostText !== toldLost) say(lost);
      toldLost = lostText;
      // 视频在哪：前面的图下好了往下挪、框变宽变窄缩放了也要说（外面的播放器跟着挪）
      const videos = frameVideos(frameVideoBoxes(WIDGET));
      const videosText = JSON.stringify(videos);
      if (videosText !== toldVideos) say(videos);
      toldVideos = videosText;
      const marked = marks.message();
      if (marked) say(marked);
    });
  };
  // 外面说哪几张只在备份里：打不开的照它占位、取回来的放回，再说一回都在哪
  const lost = lostImages(images, () => contentColumn().width, tell);
  const marks = frameMarks(tell);
  window.addEventListener('message', (event) => {
    if (event.source !== window.parent || marks.hear(event.data)) return;
    const list = parseFrameBackup(event.data);
    if (!list) return;
    lost.update(list);
    tell();
  });
  fit();
  watchRoom();
  tell();
  window.addEventListener('resize', tell);
  // 图下下来、字体到了，原版就变高：看着最外面那几层的大小
  const watch = new ResizeObserver(tell);
  watch.observe(document.body);
  for (const child of document.body.children) watch.observe(child);
  window.addEventListener('load', tell);
  passKeys(say);
  document.addEventListener(
    'click',
    (event) => {
      const target = event.target;
      if (!(target instanceof Element)) return;
      const image = target instanceof HTMLImageElement && target.matches(IMAGES) && canView(target) ? target : null;
      if (!target.closest(WIDGET) && !image) return;
      event.preventDefault();
      event.stopPropagation();
      const video = image ? null : frameVideoAt(target, WIDGET);
      say(image ? imageMessage(image) : video ? frameVideo(video) : frameOpen());
    },
    true,
  );
  // 鼠标移到能看大图的图上是放大镜（DESIGN.md「看大图」）
  document.addEventListener('pointerover', (event) => {
    const target = event.target;
    if (!(target instanceof HTMLImageElement) || !target.matches(IMAGES)) return;
    if (canView(target)) target.style.setProperty('cursor', 'zoom-in');
    else if (target.style.cursor === 'zoom-in') target.style.removeProperty('cursor');
  });
}

start();
