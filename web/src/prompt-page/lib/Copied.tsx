// 复制那个小图标：平时是两张纸，复制好了换成勾、写「已复制」，一会儿变回去。读屏念的那一句写在页上单独一行里（SaidLine），
// 按钮里面的字换了，读屏不一定念。
import { useEffect, useRef, useState } from 'react';
import { Icon } from '../../icons';
import { createStore } from '../../parts';
import './copied.css';

const SAY_MS = 1500;
const line = createStore('');

/** 刚复制过没有；叫第二个就是复制了一回 */
export function useCopied(): [boolean, () => void] {
  const [said, setSaid] = useState(false);
  const timer = useRef(0);
  // 自己说过的才由自己清掉
  const quiet = () => {
    if (!timer.current) return;
    window.clearTimeout(timer.current);
    timer.current = 0;
    line.set('');
  };
  useEffect(() => quiet, []);
  return [said, () => {
    quiet();
    line.set('已复制');
    setSaid(true);
    timer.current = window.setTimeout(() => {
      quiet();
      setSaid(false);
    }, SAY_MS);
  }];
}

/** 页上看不见的一行，只给读屏念 */
export function SaidLine() {
  const at = useRef<HTMLParagraphElement>(null);
  useEffect(
    () =>
      line.subscribe(() => {
        // 离开这一页时，格子收尾会清掉这句话，这一行可能已经先拆了
        if (at.current) at.current.textContent = line.get();
      }),
    [],
  );
  return <p ref={at} className="prompt-said" aria-live="polite" />;
}

/** quiet：旁边的按钮自己写着字，这里只换图标 */
export function Copied({ said, quiet = false }: { said: boolean; quiet?: boolean }) {
  return (
    <span className="prompt-copied" data-said={said || undefined}>
      <Icon key={said ? 'check' : 'copy'} name={said ? 'check' : 'copy'} size="md" />
      {said && !quiet && '已复制'}
    </span>
  );
}
