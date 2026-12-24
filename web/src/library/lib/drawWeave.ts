// 照页面上摆出来的样子量一遍，画知识点的线、把主题摆到它那几句旁边（知识点列表的每一组、知识点条目页都用）。
// 页面上要有：来源那一行（.kb-from）、每一句（[data-say]，末尾一个空的 <i>）、主题那一栏（[data-weave-tops]，里面一个主题一个按钮）和一张 svg.kb-lines。
import { tokenPx } from '../../parts';
import { leafPath } from '../../strands';
import { limbs } from './vine';
import { weaveLines, type Sentence } from './weaveLines';

export function drawWeave(box: HTMLElement, topicOfSay: readonly (number | undefined)[]): void {
  const svg = box.querySelector('svg.kb-lines')!;
  const column = box.querySelector<HTMLElement>('[data-weave-tops]');
  const tops = [...(column?.querySelectorAll<HTMLElement>(':scope > button') ?? [])];
  box.style.minHeight = '';
  // 窄了：线收起来，主题照顺序写在下面
  if (getComputedStyle(svg).display === 'none') return;
  const at = box.getBoundingClientRect();
  const source = box.querySelector('.kb-from')?.getBoundingClientRect();
  if (!source || !column) return;
  const pen = document.createRange();
  const elements = [...box.querySelectorAll<HTMLElement>('[data-say]')];
  const says = elements.map((element, k): Sentence => {
    const rect = element.getBoundingClientRect();
    const end = element.querySelector('i')!.getBoundingClientRect();
    pen.selectNodeContents(element);
    const right = Math.max(...[...pen.getClientRects()].map((one) => one.right)) - at.left;
    const tail = { x: end.left - at.left, y: end.top - at.top + end.height / 2 };
    return { left: rect.left - at.left, top: rect.top - at.top, height: rect.height, right, end: tail, topic: topicOfSay[k] };
  });
  const columnBox = column.getBoundingClientRect();
  const leafX = columnBox.left - at.left;
  const seed = { x: source.right - at.left + tokenPx('--sp-16'), y: source.top - at.top + source.height / 2 };
  const lineHeight = elements[0] ? parseFloat(getComputedStyle(elements[0]).lineHeight) : 0;
  const woven = weaveLines({ seed, says, topics: tops.map((one) => one.offsetHeight), leafX, lineHeight });
  // 主题照离这一栏顶上多远摆
  tops.forEach((button, i) => button.style.setProperty('--y', `${woven.tops[i]! - button.offsetHeight / 2 - (columnBox.top - at.top)}px`));
  if (woven.bottom > box.offsetHeight) box.style.minHeight = `${Math.ceil(woven.bottom)}px`;
  svg.setAttribute('width', String(Math.round(at.width)));
  svg.setAttribute('height', String(Math.ceil(Math.max(box.offsetHeight, woven.bottom))));
  const leaf = leafPath(12);
  svg.innerHTML =
    // 知识点的条目页：左边还有同一条收藏的其他条目，也从那个点上牵过去
    limbs(box, seed).join('') +
    woven.paths.map((one) => `<path class="kb-wv-line" data-k="${one.say}"${one.topic === undefined ? '' : ` data-t="${one.topic}"`} d="${one.d}"/>`).join('') +
    woven.tops.map((y, i) => `<g data-t="${i}" transform="translate(${leafX} ${y}) rotate(90)"><path class="kb-wv-leaf" d="${leaf}"/></g>`).join('') +
    `<circle class="kb-wv-seed" cx="${seed.x}" cy="${seed.y}" r="2.8"/>`;
}
