// 设计规范页的一节、一行：左边写这是什么，右边摆零件
import type { ReactNode } from 'react';

export function Section({ id, title, note, children }: { id: string; title: string; note?: string; children: ReactNode }) {
  return (
    <section className="ds-section" id={`ds-${id}`} aria-labelledby={`ds-${id}-title`}>
      <h2 className="ds-title" id={`ds-${id}-title`}>
        {title}
      </h2>
      {note && <p className="ds-note">{note}</p>}
      <div className="ds-rows">{children}</div>
    </section>
  );
}

export function Row({ name, children }: { name: string; children: ReactNode }) {
  return (
    <div className="ds-row" data-row={name}>
      <span className="ds-row-name">{name}</span>
      <div className="ds-row-parts">{children}</div>
    </div>
  );
}
