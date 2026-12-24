// 普通网页的原版在框里时 himind 自己跑的那一段（网页这条线第 03 张；怎么放进来的、为什么不受原版的规定管，见 frame.ts）。做这几件事：
//   1. 跟着屏幕高度走的东西（钉在屏幕上的顶栏底栏、铺满一屏的开头、写着 100% 高的）照第一屏定住：框和内容一样高，不定住的话贴底的跑到整页
//      最下面、铺满的盖住整页，还会越撑越高。认的办法不靠猜：请外面把框排成存的那一刻的一屏那么高，再排成两屏，跟着变了的就是（settle）；
//   2. 内容多高告诉外面（框跟着一样高，详情整个一起滚）；
//   3. 内容比框宽的（老网站不会自己变窄），说要多宽：外面把框照那么宽排、整个缩小到放得下，不切掉右边；
//   4. 补不到、打不开的图不画裂开的图标，位置留着；
//   5. 点网页里的视频（片源没存）告诉外面，由它在浏览器里打开原网页；
//   6. 外面说哪几张图只在备份里（第 06 张），这几张打不开时占好位置、说出在哪，外面在那儿画替换图和「从备份恢复」（frameLost.ts，和公众号原版同一套）；
//   7. 外面说要标黄的是哪几处，标好说出在哪（frameMarks.ts，和公众号原版同一套）。
import { lostBoxes, lostImages } from './frameLost';
import { frameMarks } from './frameMarks';
import { frameHeight, frameLost, frameOpen, frameScreen, frameWidth, parseFrameBackup } from './frameProtocol';
import { floatingPlace, frameNeeds, widthAsker } from './webFit';

/** 后台拆原版时写在 <html> 上的记号（PagePack.mark）：值是存的那一刻屏幕多高 */
const MARK = 'data-himind-original';
/** 请外面把框排成多高，最多等这么久；没排成也照现在的量 */
const WAIT_MS = 600;
/** 看这么多个元素就够知道整页要多宽：最外面几层，不往列表里一条条看 */
const MOST = 3000;
/** 最外面几层最多看这么多个：一层层往里加，够盖住 html、body 到网页自己的几层外壳 */
const OUTERMOST = 200;
const DEEPEST = 8;

export const isWebPage = () => document.documentElement.hasAttribute(MARK);

/** 整页连隔开的那几层里的元素 */
function* everything(root: ParentNode): Generator<HTMLElement> {
  for (const element of root.querySelectorAll<HTMLElement>('*')) {
    yield element;
    if (element.shadowRoot) yield* everything(element.shadowRoot);
  }
}

interface Place {
  element: HTMLElement;
  placed: boolean;
  top: string;
  height: string;
  least: string;
}

/** 可能跟着屏幕走的：最外面几层、自己另外定位的 */
function places(): Place[] {
  const found: Place[] = [];
  const note = (element: HTMLElement, outer: boolean) => {
    const style = getComputedStyle(element);
    const placed = style.position === 'fixed' || style.position === 'absolute';
    if (placed || outer) found.push({ element, placed, top: style.top, height: style.height, least: style.minHeight });
  };
  const outer = new Set<Element>([document.documentElement, document.body]);
  for (const element of document.body.querySelectorAll('*')) {
    if (outer.size < OUTERMOST && element.parentElement && outer.has(element.parentElement)) outer.add(element);
  }
  note(document.documentElement, true);
  for (const element of everything(document)) note(element, outer.has(element));
  return found;
}

/** 钉在屏幕上的（一屏高时）怎么放：底栏挪到整页最后、给它让出地方，盖住整屏的弹窗、藏在屏幕外面的收起来（webFit 的 floatingPlace）。
 *  回还要照第一屏定住的 */
function float(places: readonly Place[], screen: number): Place[] {
  const words = document.body.innerText.length;
  let room = 0;
  const kept = places.filter(({ element }) => {
    const style = getComputedStyle(element);
    if (style.position !== 'fixed') return true;
    const { top, bottom, width, height } = element.getBoundingClientRect();
    const place = floatingPlace({
      top, bottom, width, height, screen,
      across: innerWidth,
      above: parseInt(style.zIndex, 10) > 0,
      share: words ? element.innerText.length / words : 1,
    });
    const set = (name: string, value: string) => element.style.setProperty(name, value, 'important');
    if (place === 'hidden') set('visibility', 'hidden');
    if (place === 'gone') set('display', 'none');
    if (place === 'end') {
      set('top', 'auto');
      set('bottom', '0');
      room = Math.max(room, height);
    }
    return place === 'pinned';
  });
  if (room) document.body.style.setProperty('padding-bottom', `${parseFloat(getComputedStyle(document.body).paddingBottom) + room}px`, 'important');
  return kept;
}

/** 这几样这会儿放在哪、多高 */
const sizes = (found: readonly Place[]) => found.map(({ element }) => {
  const { top, height } = getComputedStyle(element);
  return { top, height };
});

/** 跟着屏幕走的照一屏时的大小、位置定住。跟着屏幕走 = 框拉成两屏时变了（doubled），缩回一屏又变回去了（now）：
 *  只比头两回不行，量到一半图才载完的高也变了，照载完之前的定住它就一直是 0 高 */
function pin(before: readonly Place[], doubled: ReturnType<typeof sizes>, now: ReturnType<typeof sizes>, screen: number): void {
  before.forEach(({ element, placed, top, height, least }, k) => {
    const set = (name: string, value: string) => element.style.setProperty(name, value, 'important');
    const two = doubled[k]!, one = now[k]!;
    if (placed && top !== two.top && one.top !== two.top && one.top.endsWith('px')) {
      set('top', one.top);
      set('bottom', 'auto');
    }
    if (height === two.height || one.height === two.height) return;
    // 写的是「至少一屏高」的：内容多了还要能长，只定最矮多高
    if (least.endsWith('%')) set('min-height', `${(parseFloat(least) / 100) * screen}px`);
    else set('height', one.height);
  });
}

/** 内容到框的左边起有多宽：从外往里看几层。自己会裁掉、会横着滚的里面，只认占了半页高的大块（有的网站整页套在一层会裁的里面）：
 *  小块多半是一长条轮播、一段横着滚的代码，本来就露不全 */
function contentWidth(): number {
  const boxes: { left: number; right: number }[] = [];
  const half = document.body.getBoundingClientRect().height / 2;
  let seen = 0;
  const look = (element: Element, depth: number, clipped: boolean) => {
    if (seen >= MOST) return;
    seen += 1;
    const style = getComputedStyle(element);
    if (style.display === 'none' || style.visibility === 'hidden' || style.position === 'fixed') return;
    const { left, right, width, height } = element.getBoundingClientRect();
    if (width > 0 && height > (clipped ? half : 0)) boxes.push({ left, right });
    if (depth >= DEEPEST) return;
    const clips = clipped || (element !== document.body && style.overflowX !== 'visible');
    for (const child of element.children) look(child, depth + 1, clips);
  };
  look(document.body, 0, getComputedStyle(document.body).overflowX !== 'visible');
  return frameNeeds(boxes, document.documentElement.clientWidth);
}

/** 排着的内容到哪为止；另外定位、伸出去的（extra，settle 里在一屏高时量的）加在后面 */
let extra = 0;
function flowBottom(): number {
  const margin = parseFloat(getComputedStyle(document.body).marginBottom) || 0;
  return document.body.getBoundingClientRect().bottom + scrollY + margin;
}
const contentHeight = () => Math.max(flowBottom() + extra, document.documentElement.scrollHeight > innerHeight ? document.documentElement.scrollHeight : 0);

function hideBroken(event: Event): void {
  if (event.target instanceof HTMLImageElement) event.target.style.setProperty('visibility', 'hidden', 'important');
}

export function startWebPage(say: (message: object) => void): void {
  const screen = Number(document.documentElement.getAttribute(MARK)) || innerHeight;
  // 出错的那一下不往上冒，要在往下传的时候接；这一段跑之前就没打开的，下面再过一遍
  document.addEventListener('error', hideBroken, true);
  for (const one of everything(document)) {
    if (one instanceof HTMLImageElement && one.complete && one.naturalWidth === 0) one.style.setProperty('visibility', 'hidden', 'important');
    if (one.shadowRoot) one.shadowRoot.addEventListener('error', hideBroken, true);
  }
  document.addEventListener('click', (event) => {
    if (!(event.target instanceof Element) || !event.target.closest('video')) return;
    event.preventDefault();
    say(frameOpen());
  }, true);

  let ready = false;
  let queued = false;
  let toldLost = '';
  // 外面说过有图只在备份里才去整页找（平常一张都没丢，量一回高不用把整页走一遍）
  let missing = false;
  let lastHeight = 0;
  let lastWidth = -1;
  const width = widthAsker();
  const pictures = () => [...everything(document)].filter((one): one is HTMLImageElement => one instanceof HTMLImageElement);
  const tell = () => {
    if (!ready || queued) return;
    queued = true;
    requestAnimationFrame(() => {
      queued = false;
      const wide = width(contentWidth(), document.documentElement.clientWidth);
      if (wide !== lastWidth) say(frameWidth((lastWidth = wide)));
      // 差一个像素的不说：有的老网页的底总跟着框走，零头进上去又进上去，会一直涨
      const height = Math.ceil(contentHeight());
      if (Math.abs(height - lastHeight) > 1) say(frameHeight((lastHeight = height), null, null));
      const marked = marks.message();
      if (marked) say(marked);
      if (!missing) return;
      const lost = frameLost(lostBoxes(pictures()));
      const text = JSON.stringify(lost);
      if (text !== toldLost) say(lost);
      toldLost = text;
    });
  };
  /** 请外面把框排成这么高，排好了（或者等够了）再往下 */
  const resized = (height: number) =>
    new Promise<void>((done) => {
      if (Math.abs(innerHeight - height) < 1) return done();
      const heard = () => Math.abs(innerHeight - height) < 1 && done();
      addEventListener('resize', heard);
      setTimeout(done, WAIT_MS);
      say(frameScreen(height));
    });
  const settle = async () => {
    // 有过渡动画的，变了也要等一会儿才量得出来
    const still = document.createElement('style');
    still.textContent = '*, ::before, ::after { transition: none !important }';
    document.head.append(still);
    await resized(screen);
    const before = float(places(), screen);
    await resized(screen * 2);
    const doubled = sizes(before);
    await resized(screen);
    // 框没排回来（等够了也没应）的，这会儿量的还是两屏时的，只好照头一回的定
    pin(before, doubled, Math.abs(innerHeight - screen) < 1 ? sizes(before) : before, screen);
    extra = Math.max(0, document.documentElement.scrollHeight - Math.max(flowBottom(), innerHeight));
    ready = true;
    tell();
  };
  const lost = lostImages(pictures, () => document.documentElement.clientWidth, () => tell(), '原版/');
  const marks = frameMarks(() => tell());
  addEventListener('message', (event) => {
    if (event.source !== window.parent || marks.hear(event.data)) return;
    const list = parseFrameBackup(event.data);
    if (!list) return;
    missing ||= list.names.length > 0;
    lost.update(list);
    tell();
  });
  // 样式都到了再量：都在本机，很快；图可能还在补，不等
  const styled = () => [...document.querySelectorAll<HTMLLinkElement>('link[rel="stylesheet"]')].every((one) => one.sheet);
  const wait = (left: number) => (styled() || left <= 0 ? void settle() : setTimeout(() => wait(left - 1), 30));
  wait(50);
  addEventListener('resize', tell);
  const watch = new ResizeObserver(tell);
  watch.observe(document.body);
  for (const child of document.body.children) watch.observe(child);
}
