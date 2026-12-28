// 展开的那块里，字怎么排：放得下就分两三栏，一眼看全；放不下就一栏，在里面滚。
// 画面很矮的（扁的横图、窄窗口）让字撑高一点；画面够高就跟画面齐，多的在里面滚。直接改这几个元素的样式，回字那一栏最后多高。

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

/** 放得下回 true */
export function fitWords({ box, text, code }: WordsAt): boolean {
  const wide = box.clientWidth, room = box.clientHeight, least = code ? CODE_LEAST : LEAST;
  const lay = (columns: number, each: number) => {
    text.style.columnCount = String(columns);
    text.style.columnGap = `${GUTTER}px`;
    text.style.width = `${each * columns + GUTTER * (columns - 1)}px`;
  };
  for (let n = 1; n === 1 || (wide - GUTTER * (n - 1)) / n >= least; n++) {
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

/** 画面 tall 高，字最多撑到 most */
export function layWords(at: WordsAt, tall: number, most: number): number {
  const { side, box, text } = at, set = (height: number) => void (side.style.height = `${height}px`);
  const fits = () => {
    const all = fitWords(at);
    box.toggleAttribute('data-fits', all);
    return all;
  };
  set(tall);
  let high = tall;
  if (!fits()) {
    // 题目、按钮那几行多高：量字从哪起，不拿总高减——画面很矮、没有画面时，总高连它们都装不下
    const chrome = box.getBoundingClientRect().top - side.getBoundingClientRect().top, to = Math.min(most, chrome + text.scrollHeight + 4);
    if (to > tall) {
      set((high = to));
      // 放得下了，就正好到最后一行
      if (fits()) set((high = Math.max(tall, Math.ceil(chrome + text.offsetHeight))));
      fits();
    }
  }
  fadeEdges(box);
  return high;
}
