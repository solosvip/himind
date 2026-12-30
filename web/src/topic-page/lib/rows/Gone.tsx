// 一节末尾：不算数了的、哪儿都没写着的几句，收成一行「已划掉 N 句」，点开才列。
import { useState } from 'react';
import type { Past } from '../../../bridge';
import { Icon } from '../../../icons';
import { Grow } from '../fold/Grow';
import type { Ages } from './ages';
import { OldSay } from './OldSay';
import './rows.css';

export function Gone({ olds, ages }: { olds: readonly Past[]; ages: Ages }) {
  const [open, setOpen] = useState(false);
  return (
    <div className="tp-gone">
      <button type="button" className="tp-row-act part-focus" aria-expanded={open} onClick={() => setOpen(!open)}>
        {`已划掉 ${olds.length} 句`}
        <Icon name="chevronD" size="sm" />
      </button>
      <Grow as="div" className="tp-olds" show={open}>
        {olds.map((old) => <OldSay key={old.id} old={old} {...ages} />)}
      </Grow>
    </div>
  );
}
