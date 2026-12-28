// 条目页左边那几根线：都从来源那一行的点上出来，一根牵到中间这一条的分类那一行，其余贴着栏边往下走、到了那一行往左拐。
const n = (value: number) => Math.round(value * 10) / 10;

export interface Point {
  x: number;
  y: number;
}

/** 牵到中间：两头水平、中间一道缓弯 */
export const mainPath = (seed: Point, to: Point): string => {
  const mid = seed.x + (to.x - seed.x) / 2;
  return `M${n(seed.x)} ${n(seed.y)}C${n(mid)} ${n(seed.y)} ${n(mid)} ${n(to.y)} ${n(to.x)} ${n(to.y)}`;
};

/** 左边第 k 根（共 count 根）：先下到点下面一点，贴着栏边走到那一行上面，拐向那一行字的末尾 */
export function limbPath(seed: Point, k: number, count: number, textEnd: number, y: number): string {
  const x = seed.x - 3 - (count - 1 - k) * Math.min(2, 12 / count);
  const end = Math.min(x - 12, textEnd + 9);
  const down = `M${n(seed.x)} ${n(seed.y)}C${n(seed.x)} ${n(seed.y + 8)} ${n(x)} ${n(seed.y + 6)} ${n(x)} ${n(seed.y + 14)}L${n(x)} ${n(y - 13)}`;
  return `${down}Q${n(x)} ${n(y)} ${n(x - 9)} ${n(y)}L${n(end)} ${n(y)}`;
}

/** 左边那几样（[data-limb]）每样一根，从来源那个点上出来 */
export function limbs(box: HTMLElement, seed: Point): string[] {
  const at = box.getBoundingClientRect();
  const all = [...box.querySelectorAll<HTMLElement>('[data-limb]')];
  const pen = document.createRange();
  return all.flatMap((limb, k) => {
    pen.selectNodeContents(limb.lastElementChild!);
    const first = pen.getClientRects()[0];
    if (!first) return [];
    return [`<path class="kb-en-limb" d="${limbPath(seed, k, all.length, first.right - at.left, first.top - at.top + first.height / 2)}"/>`];
  });
}

/** 照摆出来的样子量一遍画上；窄了（那张图收起来了）不画 */
export function drawVine(box: HTMLElement): void {
  const svg = box.querySelector('svg.kb-lines')!;
  if (getComputedStyle(svg).display === 'none') return;
  const at = box.getBoundingClientRect();
  const source = box.querySelector('.kb-en-src .kb-from')?.getBoundingClientRect();
  if (!source) return;
  const seed = { x: source.right - at.left + 16, y: source.top - at.top + source.height / 2 };
  // 牵到中间这一条：题目左边有首字那一格就接到它左边正中，没有就接分类那一行
  const to = (box.querySelector('.kb-en-head .letter-badge') ?? box.querySelector('.kb-en-kind'))?.getBoundingClientRect();
  const paths = to ? [`<path class="kb-en-main" d="${mainPath(seed, { x: to.left - at.left - 12, y: to.top - at.top + to.height / 2 })}"/>`] : [];
  paths.push(...limbs(box, seed));
  svg.setAttribute('width', String(Math.round(at.width)));
  svg.setAttribute('height', String(Math.ceil(box.offsetHeight)));
  svg.innerHTML = `${paths.join('')}<circle class="kb-wv-seed" cx="${n(seed.x)}" cy="${n(seed.y)}" r="3"/>`;
}
