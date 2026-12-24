// 照页面上摆出来的样子量一遍，画知识点的线、把主题摆到它那几句旁边（知识点列表的每一组、知识点条目页都用）。
// 页面上要有：来源那一行（.kb-from）、每一句（[data-say]，末尾一个空的 <i>；同一个 li 里的 .kb-quote 是它的原话，线也绕开）、
// 主题那一栏（[data-weave-tops]，里面一个主题一个按钮）和一张 svg.kb-lines。
// 几组一起画时先把每一组都量好，再一起写上去：量一组写一组的话，写一回浏览器就得整页重算一回，打开一屏知识点要多花一百多毫秒。
import { tokenPx } from '../../parts';
import { leafPath, veinPath } from '../../strands';
import { limbs } from './vine';
import { weaveLines, type Block, type Sentence } from './weaveLines';

/** 挖叶脉用的遮罩一片一个，名字不能撞 */
let masks = 0;

/** 一个主题的叶子：这一组里说到它的句子越多越大；叶脉是把叶子挖掉一点、露出底下的纸，换哪种纸都对 */
function topicLeaf(topic: number, x: number, y: number, says: number): string {
  const r = 12 + Math.min(6, says) * 0.7;
  const id = `kb-veins-${++masks}`;
  const box = `x="${-r * 1.2}" y="${-r * 1.2}" width="${r * 2.4}" height="${r * 1.4}"`;
  // 遮罩只认明暗：白的留下，黑的挖掉，挖多深看 stroke-opacity
  const veins = `<path d="${veinPath(r, 7)}" fill="none" stroke="black" stroke-opacity=".34" stroke-width=".5"/>`;
  const mask = `<mask id="${id}" maskUnits="userSpaceOnUse" ${box}><rect ${box} fill="white"/>${veins}</mask>`;
  return `<g data-t="${topic}" transform="translate(${x} ${y}) rotate(90)">${mask}<path class="kb-wv-leaf" mask="url(#${id})" d="${leafPath(r)}"/></g>`;
}

export interface Group {
  box: HTMLElement;
  /** 每一句进了第几个主题；没进的空着 */
  topicOfSay: readonly (number | undefined)[];
}

export function drawWeaves(groups: readonly Group[]): void {
  for (const { box } of groups) if (box.style.minHeight) box.style.minHeight = '';
  const ready = groups.map(look);
  for (const write of ready) write?.();
}

/** 量一组：只看不改。回的是要写上去的那一步；窄了不画线的、缺了东西的没有 */
function look({ box, topicOfSay }: Group): (() => void) | null {
  const svg = box.querySelector('svg.kb-lines')!;
  const column = box.querySelector<HTMLElement>('[data-weave-tops]');
  const tops = [...(column?.querySelectorAll<HTMLElement>(':scope > button') ?? [])];
  // 窄了：线收起来，主题照顺序写在下面
  if (getComputedStyle(svg).display === 'none') return null;
  const at = box.getBoundingClientRect();
  const source = box.querySelector('.kb-from')?.getBoundingClientRect();
  if (!source || !column) return null;
  const pen = document.createRange();
  const written = (element: Element): Block => {
    const rect = element.getBoundingClientRect();
    pen.selectNodeContents(element);
    const right = Math.max(...[...pen.getClientRects()].map((one) => one.right)) - at.left;
    return { top: rect.top - at.top, height: rect.height, right };
  };
  const elements = [...box.querySelectorAll<HTMLElement>('[data-say]')];
  const says = elements.map((element, k): Sentence => {
    const end = element.querySelector('i')!.getBoundingClientRect();
    const under = [...(element.closest('li')?.querySelectorAll('.kb-quote') ?? [])].map(written);
    const tail = { x: end.left - at.left, y: end.top - at.top + end.height / 2 };
    return { ...written(element), left: element.getBoundingClientRect().left - at.left, end: tail, topic: topicOfSay[k], under };
  });
  const columnBox = column.getBoundingClientRect();
  const leafX = columnBox.left - at.left;
  const seed = { x: source.right - at.left + tokenPx('--sp-16'), y: source.top - at.top + source.height / 2 };
  const lineHeight = elements[0] ? parseFloat(getComputedStyle(elements[0]).lineHeight) : 0;
  const heights = tops.map((one) => one.offsetHeight);
  const tall = box.offsetHeight;
  const woven = weaveLines({ seed, says, topics: heights, leafX, lineHeight });
  const drawing =
    // 知识点的条目页：左边还有同一条收藏的其他条目，也从那个点上牵过去
    limbs(box, seed).join('') +
    woven.paths.map((one) => `<path class="kb-wv-line" data-k="${one.say}"${one.topic === undefined ? '' : ` data-t="${one.topic}"`} d="${one.d}"/>`).join('') +
    woven.tops.map((y, i) => topicLeaf(i, leafX, y, topicOfSay.filter((topic) => topic === i).length)).join('') +
    `<circle class="kb-wv-seed" cx="${seed.x}" cy="${seed.y}" r="2.8"/>`;
  return () => {
    // 主题照离这一栏顶上多远摆
    tops.forEach((button, i) => button.style.setProperty('--y', `${woven.tops[i]! - heights[i]! / 2 - (columnBox.top - at.top)}px`));
    if (woven.bottom > tall) box.style.minHeight = `${Math.ceil(woven.bottom)}px`;
    svg.setAttribute('width', String(Math.round(at.width)));
    svg.setAttribute('height', String(Math.ceil(Math.max(tall, woven.bottom))));
    svg.innerHTML = drawing;
  };
}
