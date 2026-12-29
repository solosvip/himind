// 一段能照着填的模板：先露几行（露多少写在样式里），没露全的底下一颗「展开全文」；复制的总是整段。
import { useLayoutEffect, useRef, useState } from 'react';
import { Icon } from '../../../icons';
import { Button } from '../../../parts';
import { blanks } from '../../../shared';
import { resize } from '../fold/folding';

/** 全角的括号自带半个字的空，写在一行开头像是缩进了：收掉它（data-wide） */
const WIDE = /^[〔【]/;

interface TemplateProps {
  text: string;
  open: boolean;
  onToggle(): void;
  onCopy(text: string, said: string): void;
}

export function Template({ text, open, onToggle, onCopy }: TemplateProps) {
  const box = useRef<HTMLDivElement>(null), body = useRef<HTMLDivElement>(null);
  const [cut, setCut] = useState(false);
  /** 点「展开全文」「收起」那一刻这一块在哪、多高 */
  const was = useRef<DOMRect | null>(null);
  useLayoutEffect(() => {
    const el = body.current!, from = was.current;
    was.current = null;
    const look = () => {
      // 正变着高时读不到最多露多高，不算
      const most = parseFloat(getComputedStyle(el).maxHeight);
      if (most) setCut(el.scrollHeight > most + 1);
    };
    look();
    if (from) resize(box.current!, el, from);
    if (open) return;
    const watch = new ResizeObserver(look);
    watch.observe(el);
    return () => watch.disconnect();
  }, [text, open]);
  const toggle = () => {
    was.current = box.current!.getBoundingClientRect();
    onToggle();
  };
  return (
    <div className="tp-tpl" data-cut={cut || undefined} data-open={open || undefined} ref={box}>
      <div className="tp-tpl-in" ref={body}>
        {/* 浮着的写在前面，头一行的字才让得开它 */}
        <span>
          <Button size="sm" icon="copy" onClick={() => onCopy(text, cut && !open ? '已复制全文' : '已复制')}>
            复制
          </Button>
        </span>
        <pre>
          {blanks(text).map(({ text: words, blank }, i) =>
            blank ? (
              <mark key={i} data-wide={WIDE.test(words) || undefined}>
                {words}
              </mark>
            ) : (
              words
            ),
          )}
        </pre>
      </div>
      {(cut || open) && (
        <button type="button" className="tp-tpl-more part-focus" aria-expanded={open} onClick={toggle}>
          {open ? '收起' : '展开全文'}
          <Icon name="chevronD" size="sm" />
        </button>
      )}
    </div>
  );
}
