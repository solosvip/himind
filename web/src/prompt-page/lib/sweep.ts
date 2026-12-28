// 复制的时候，字上像鼠标选中一样从头扫到尾，停一下再淡掉。减少动态效果时不扫，只有按钮上写「已复制」。
// 扫的那一道画在字这个行内元素的背景上：行内元素折了行、分了栏，背景照旧当成接着的一长条，所以是一行接一行扫过去。
import { reducedMotion, tokenText } from '../../parts';

const NAME = 'prompt-sweep';
const MS = 1500;

export function sweep(words: Iterable<HTMLElement | null>): void {
  if (reducedMotion()) return;
  const ink = tokenText('--c-prompt-sweep');
  for (const el of words) {
    if (!el) continue;
    for (const one of el.getAnimations()) if (one.id === NAME) one.cancel();
    const [none, full] = [{ backgroundSize: '0 100%', '--prompt-ink': ink }, { backgroundSize: '100% 100%', '--prompt-ink': ink }];
    el.animate([none, { ...full, offset: 0.24 }, { ...full, offset: 0.72 }, { ...full, '--prompt-ink': 'transparent' }], MS).id = NAME;
  }
}
