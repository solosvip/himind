// 指到名字上时，胶片的画面抬多高、背后的字怎么排：刚好露出字；字多的抬到只剩一条画面边，底下淡出。直接改这几个元素（这几样 React 不写）。
// 一截一段的（beats）各写各的，一起抬到最长的那段那么高。排成几栏的（page）：一条折成几行、挨着名字的那一行放得下，就只抬它；
// 放不下，几行接着往下排，每行一样多。没有画面的（bare）字一直露着，只看要不要淡出。

/** 一栏最窄多少、几栏之间；字底下多留的一点；上面留的（--sp-8） */
const COLUMN = 260, GUTTER = 24, SPARE = 10, INSET = 8;

const all = (root: HTMLElement, selector: string) => [...root.querySelectorAll<HTMLElement>(selector)];

/** 不管抬多高，它们自己各要多高 */
function needs(some: readonly HTMLElement[]): number[] {
  for (const one of some) one.dataset.measure = '';
  const high = some.map((one) => one.offsetHeight + SPARE);
  for (const one of some) delete one.dataset.measure;
  return high;
}

const more = (one: HTMLElement, on: boolean) => one.toggleAttribute('data-more', on);

/** 一栏多宽、放得下几栏；写不下时只淡最后一栏 */
function columnsIn(columns: readonly HTMLElement[], last: HTMLElement) {
  const wide = Math.min(...columns.map((one) => one.clientWidth)), count = Math.max(1, Math.floor((wide + GUTTER) / (COLUMN + GUTTER)));
  last.style.setProperty('--fade', count > 1 ? `${Math.round((wide - GUTTER * (count - 1)) / count) + GUTTER}px` : '100%');
  return { wide, count };
}

/** most：最多抬多高 */
export function fitWords(root: HTMLElement, most: number): void {
  const words = all(root, '.prompt-cut-words'), columns = all(root, '.prompt-cut-columns'), last = words.at(-1);
  if (!last) return;
  let high = 0;
  if (columns.length) {
    const lines = all(root, '.prompt-strip-line');
    for (const one of columns) one.removeAttribute('style');
    const { wide, count } = columnsIn(columns, last), alone = needs([last])[0]! <= most, n = columns.length;
    lines.forEach((one, index) => one.toggleAttribute('data-still', alone && index < n - 1));
    if (!alone && n > 1) {
      columns.forEach(({ style }, index) => {
        style.width = `${wide * n + GUTTER * (n - 1)}px`;
        style.columns = String(count * n);
        style.marginLeft = `${-index * (wide + GUTTER)}px`;
      });
    }
    high = Math.max(...needs(alone ? [last] : words));
    if (high > most) for (const { style } of columns) style.height = `${most - INSET}px`;
    words.forEach((one) => more(one, one === last && high > most));
  } else {
    const each = needs(words);
    high = Math.max(...each);
    words.forEach((one, index) => more(one, each[index]! > most));
  }
  root.style.setProperty('--rise', `${Math.min(most, high)}px`);
}

/** 一直露着的：写不下的淡出 */
export function fadeWords(root: HTMLElement): void {
  for (const one of all(root, '.prompt-cut-words')) {
    const columns = one.querySelector<HTMLElement>('.prompt-cut-columns');
    if (columns) columnsIn([columns], one);
    const inside = columns ?? one;
    more(one, inside.scrollHeight > inside.clientHeight + 1 || inside.scrollWidth > inside.clientWidth + 1);
  }
}
