// 知识点列表里每一组的线什么时候画：这一趟新摆上来的几组一起画，句子那一栏换了大小的重画，没变的不动。
import { drawWeaves } from './drawWeave';

const GROUP = '.kb-wv-in';
const saysOf = (box: Element) => box.querySelector<HTMLElement>('[data-weave-says]')!;
const sizeOf = (el: Element) => {
  const { width, height } = el.getBoundingClientRect();
  return `${width} ${height}`;
};

/** 画好了线的几组，和画的时候句子那一栏多大 */
const drawn = new WeakMap<Element, string>();

function draw(boxes: readonly HTMLElement[]): void {
  drawWeaves(
    boxes.map((box) => {
      drawn.set(box, sizeOf(saysOf(box)));
      const says = [...box.querySelectorAll<HTMLElement>('[data-say]')];
      return { box, topicOfSay: says.map(({ dataset }) => (dataset.of === undefined ? undefined : Number(dataset.of))) };
    }),
  );
}

/** 窗口拖宽拖窄、字体到了：换了大小的几组一起重画。刚盯上时也会报一回，大小没变就不画第二遍 */
let watching: ResizeObserver | null = null;
const watch = () =>
  (watching ??= new ResizeObserver((entries) => {
    const boxes = entries.flatMap(({ target }) => target.closest<HTMLElement>(GROUP) ?? []);
    draw(boxes.filter((box) => drawn.get(box) !== sizeOf(saysOf(box))));
  }));

/** 从这一组摆上来（或换了内容）起一直画着；回的是不要了的时候叫的 */
export function keepWoven(box: HTMLElement): () => void {
  // 这一趟新摆上来的几组这时都已经在页面上了：头一组来叫的时候一起画，后面几组来叫时已经画好
  draw([...box.closest('.kb-weave')!.querySelectorAll<HTMLElement>(GROUP)].filter((one) => !drawn.has(one)));
  const says = saysOf(box);
  watch().observe(says);
  return () => {
    drawn.delete(box);
    watch().unobserve(says);
  };
}
