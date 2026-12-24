// 页上的字接成一段一段的：同一块里挨着的（中间夹着加粗、链接、换了颜色的字）接成一段，要标的字从加粗上跨过去也认得出。
// 换行、图片、按钮、另起一块、不要标的那一块，都把前后断开。

export interface TextRun {
  text: string;
  nodes: readonly Text[];
  /** 每个节点从这一段的第几个字开始 */
  starts: readonly number[];
}

/** 自己占一格的：前后的字不算挨着 */
const APART = 'br, img, svg, video, audio, canvas, iframe, input, textarea';

export function textRuns(root: Element, wanted: (node: Node) => boolean): TextRun[] {
  const runs: { text: string; nodes: Text[]; starts: number[] }[] = [];
  const known = new Map<Element, boolean>();
  /** 这个元素和前后的字排在同一行里 */
  const flows = (element: Element) => {
    const seen = known.get(element);
    if (seen !== undefined) return seen;
    const value = !element.matches(APART) && getComputedStyle(element).display === 'inline';
    known.set(element, value);
    return value;
  };
  const blockOf = (node: Node) => {
    let element = node.parentElement;
    while (element && element !== root && flows(element)) element = element.parentElement;
    return element;
  };
  let block: Element | null = null;
  let broken = true;
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT);
  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    if (node instanceof Element) {
      broken ||= !flows(node);
      continue;
    }
    if (!wanted(node)) {
      broken = true;
      continue;
    }
    const home = blockOf(node);
    if (broken || home !== block) runs.push({ text: '', nodes: [], starts: [] });
    broken = false;
    block = home;
    const run = runs.at(-1)!;
    run.nodes.push(node as Text);
    run.starts.push(run.text.length);
    run.text += node.nodeValue ?? '';
  }
  return runs;
}

/** 这一段的第 from 个字到第 to 个字（不含），圈出来 */
export function rangeOf(run: TextRun, from: number, to: number): Range {
  const last = (at: number) => run.starts.findLastIndex((start) => start <= at);
  const head = last(from), tail = last(to - 1);
  const range = new Range();
  range.setStart(run.nodes[head]!, from - run.starts[head]!);
  range.setEnd(run.nodes[tail]!, to - run.starts[tail]!);
  return range;
}
