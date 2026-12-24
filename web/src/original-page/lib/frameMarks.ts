// 从搜索结果、从知识库的一句原话点开这一篇时，外面说要标哪几处：在原版的字上垫黄底，再说出该看的是哪一块，外面滚过去。
// 垫黄底用浏览器的自定义高亮（CSS.highlights），不改原版的字，只往它的 <head> 里加一条样式；找字和窗口里的详情是同一份（marks 模块）。
// 那一处前面的图没载完时它还会往下挪：等那几张好了再说，最多等 WAIT_MS。先自己滚了、点了的，就不说了，免得把人拽走。
import { findMarks } from '../../marks';
import { frameMarked, parseFrameMarks, type FrameBox, type FrameMarks } from './frameProtocol';

const NAME = 'himind-mark';
const WAIT_MS = 2500;
/** 写在页面里、画不出来的字 */
const UNSEEN = 'script, style, noscript, template';
/** 网页里收起来的一块，点开才看得到 */
const FOLDED = 'details:not([open])';
const TOUCHES = ['wheel', 'pointerdown', 'keydown'];

function visible(node: Node): boolean {
  const at = node.parentElement;
  return !!at && !at.closest(UNSEEN) && at.checkVisibility({ visibilityProperty: true });
}

/** 看得见的字里一处都没有、只在收起来的那几块里：把那一块展开再标（浏览器自己按 ⌘F 找也是这样） */
function find(marks: FrameMarks): Range[] {
  if (!marks.words.length) return [];
  const seen = () => findMarks(document.body, marks, visible);
  const ranges = seen();
  if (ranges.length || !document.querySelector(FOLDED)) return ranges;
  const [first] = findMarks(document.body, marks, (node) => !!node.parentElement && !node.parentElement.closest(UNSEEN));
  const fold = () => first?.startContainer.parentElement?.closest<HTMLDetailsElement>(FOLDED);
  for (let at = fold(); at; at = fold()) at.open = true;
  return first ? seen() : [];
}

/** 这几处一共占哪一块；一处都没画出来是 null */
function boxOf(ranges: readonly Range[]): FrameBox | null {
  const rects = ranges.map((one) => one.getBoundingClientRect()).filter((one) => one.height > 0);
  if (!rects.length) return null;
  const left = Math.min(...rects.map((one) => one.left)), top = Math.min(...rects.map((one) => one.top));
  return { left, top, width: Math.max(...rects.map((one) => one.right)) - left, height: Math.max(...rects.map((one) => one.bottom)) - top };
}

/** 排在它前面、还没载完的图（离得远才去取的不算：不滚过去它一直不来） */
const waitsFor = (at: Range) => [...document.images].some((image) =>
  !image.complete && image.loading !== 'lazy' && !!(image.compareDocumentPosition(at.startContainer) & Node.DOCUMENT_POSITION_FOLLOWING));

/** tell：叫 frame.ts、webPage.ts 再说一回（排版变了它们自己也会说），说的时候来问 message */
export function frameMarks(tell: () => void) {
  const style = document.createElement('style');
  /** 外面最近是第几回问、最近回的那一句 */
  let ask = 0;
  let told = '';
  let ranges: Range[] = [];
  let ready = false;
  let timer = 0;
  let touched = false;
  const mark = (marks: FrameMarks) => {
    ask = marks.ask;
    told = '';
    touched = false;
    ready = false;
    clearTimeout(timer);
    ranges = find(marks);
    // 一处都不用标、也从来没标过：不往原版里加东西
    if (!ranges.length && !style.isConnected) return;
    style.textContent = `::highlight(${NAME}) { background-color: ${marks.color}; }`;
    document.head.append(style);
    CSS.highlights.set(NAME, new Highlight(...ranges));
    if (!marks.quoted) ranges = ranges.slice(0, 1);
    timer = window.setTimeout(() => {
      ready = true;
      tell();
    }, WAIT_MS);
  };
  for (const kind of TOUCHES) document.addEventListener(kind, () => (touched = true), { capture: true, passive: true });
  // 图到了、可大小没变时，看着排版的那一位不会来问
  for (const kind of ['load', 'error']) document.addEventListener(kind, () => void (ranges.length && !ready && tell()), true);
  return {
    /** 外面来的一句话是不是说这件事的；是就照它标（同一回可能说几遍，标一次就行） */
    hear(data: unknown): boolean {
      const marks = parseFrameMarks(data);
      if (marks && marks.ask > ask) {
        mark(marks);
        tell();
      }
      return !!marks;
    },
    /** 该告诉外面的那一句；还不到时候、和上回说的一样是 null */
    message(): object | null {
      if (!ask) return null;
      const [first] = ranges;
      ready ||= !first || !waitsFor(first);
      if (!ready) return null;
      const said = frameMarked(ask, touched ? null : boxOf(ranges), innerWidth);
      const text = JSON.stringify(said);
      if (text === told) return null;
      told = text;
      return said;
    },
  };
}
