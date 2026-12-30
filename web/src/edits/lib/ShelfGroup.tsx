// 归好的一组：哪一类、几条，先列三条，「还有 N 条」点了全列出来。
import type { ReactNode } from 'react';
import { Icon } from '../../icons';
import type { EditFeed } from './editFeed';
import { PathName } from './PathName';
import { FEW, onIn, type Shelf } from './readEdits';
import type { Shelves } from './shelves';

export interface ShelfGroupProps {
  feed: EditFeed;
  shelf: Shelf;
  look: ReturnType<Shelves['look']>;
  open: boolean;
  children: ReactNode[];
}

export function ShelfGroup({ feed, shelf, look, open, children }: ShelfGroupProps) {
  const rest = children.length - FEW;
  const toggle = () => {
    const view = feed.view.get(), next = new Set(view.open);
    if (!next.delete(shelf.key)) next.add(shelf.key);
    feed.view.set({ ...view, open: next });
  };
  return (
    <section className="ed-group">
      <header>
        <Icon name={look.icon} size="md" />
        <h2 data-content=""><PathName {...look} /></h2>
        <span className="ed-n">{onIn(shelf)} 条</span>
      </header>
      <ul>{open ? children : children.slice(0, FEW)}</ul>
      {rest > 0 && (
        <button type="button" className="ed-more part-focus" aria-expanded={open} onClick={toggle}>
          <Icon name="chevronD" size="sm" />{open ? '收起' : `还有 ${rest} 条`}
        </button>
      )}
    </section>
  );
}
