// 「在做」的按钮（DESIGN.md「零件」）：图标换成呼吸的小点，点了不算。不用 disabled：焦点留在按钮上，
// 用键盘按的人不会被甩回页面开头；读屏软件念「在忙」。主要次要按钮、玻璃上的白按钮、行里的小按钮都用这一份。
// 标着 aria-disabled 的（别的事在做、这时点不了）一样点了不算：样子是点不了的，点了就不该照办。
import type { MouseEvent, MouseEventHandler } from 'react';

export function busyProps(busy: boolean, onClick: MouseEventHandler<HTMLButtonElement> | undefined, ariaDisabled?: boolean | 'true' | 'false') {
  return {
    'aria-busy': busy || undefined,
    'aria-disabled': busy || ariaDisabled || undefined,
    onClick: (event: MouseEvent<HTMLButtonElement>) => {
      if (busy || ariaDisabled === true || ariaDisabled === 'true') {
        event.preventDefault();
        return;
      }
      onClick?.(event);
    },
  };
}
