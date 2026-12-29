// 展开的那块里，字怎么排：放得下就分两三栏，一眼看全；放不下就一栏，在里面滚。
// 画面很矮的（扁的横图、窄窗口）让字撑高一点，没有画面的能撑满一屏；画面够高就跟画面齐，多的在里面滚。直接改这几个元素的样式，回字那一栏最后多高。

export interface WordsAt {
  /** 字那一栏 */
  side: HTMLElement;
  /** 装字的框，会滚 */
  box: HTMLElement;
  text: HTMLElement;
  /** 用等宽字的 */
  code: boolean;
}

/** 一栏最宽、最窄多少；几栏之间；一栏时留给滚动条的 */
const WIDEST = 600, ONLY = 640, LEAST = 400, CODE_LEAST = 320, GUTTER = 48, BAR = 16;
/** 短短几句拆成两栏，反而不好读：没有画面的十二行以内、画面很矮的四行以内不多分 */
const EASY = 288, FEW = 96;

/** 放得下回 true。平时从一栏起，放不下多分一栏；full 是直接分到最多，这样最矮 */
export function fitWords({ box, text, code }: WordsAt, full = false): boolean {
  const wide = box.clientWidth, room = box.clientHeight, most = Math.max(1, Math.floor((wide + GUTTER) / ((code ? CODE_LEAST : LEAST) + GUTTER)));
  const lay = (columns: number, each: number) => {
    text.style.columnCount = String(columns);
    text.style.columnGap = `${GUTTER}px`;
    text.style.width = `${each * columns + GUTTER * (columns - 1)}px`;
  };
  for (let n = full ? most : 1; n <= most; n++) {
    lay(n, Math.min((wide - GUTTER * (n - 1)) / n, WIDEST));
    if (text.scrollHeight <= room) return true;
  }
  lay(1, Math.min(wide - BAR, ONLY));
  return false;
}

/** 上下还有没露出来的：那一头淡掉 */
export function fadeEdges(box: HTMLElement) {
  box.toggleAttribute('data-up', box.scrollTop > 2);
  box.toggleAttribute('data-down', box.scrollTop + box.clientHeight < box.scrollHeight - 2);
}

/** 画面 tall 高（没有画面、画面在上面的是 0），字最多撑到 most */
export function layWords(at: WordsAt, tall: number, most: number): number {
  const { side, box, text } = at, set = (height: number) => void (side.style.height = `${height}px`);
  // 题目、按钮那几行多高：量字从哪起，不拿总高减——画面很矮时，总高连它们都装不下
  const chrome = box.getBoundingClientRect().top - side.getBoundingClientRect().top, first = Math.max(tall, Math.min(most, chrome + (tall ? FEW : EASY)));
  set(first);
  let all = fitWords(at);
  if (!all && most > first) {
    set(most);
    all = fitWords(at, true);
  }
  box.toggleAttribute('data-fits', all);
  // 正好到最后一行；还放不下的，撑到头，在里面滚
  const high = Math.max(tall, Math.min(most, Math.ceil(chrome + text.scrollHeight)));
  set(high);
  fadeEdges(box);
  return high;
}
