// 一节收成一行：名字、一句话、小箭头；点了原地展开，那句话还留着，正文里不写第二遍。
import type { ReactNode } from 'react';
import { Icon } from '../../../icons';
import { Spelled } from '../Spelled';
import './folded.css';
import { Grow } from './Grow';

/** 哪几节展开着，由谁管 */
export interface Folds {
  opened: ReadonlySet<string>;
  /** 要马上滑到这一节里的某一句：直接摆好，不慢慢长 */
  still: boolean;
  onToggle(id: string): void;
}

interface FoldedProps {
  /** 节题上的 data-head */
  id: string;
  name: string;
  /** 收着时名字后面那一句 */
  line: string;
  folds: Folds;
  children: ReactNode;
}

export function Folded({ id, name, line, folds, children }: FoldedProps) {
  const open = folds.opened.has(id), toggle = () => folds.onToggle(id);
  return (
    <div className="tp-fold" data-open={open || undefined}>
      <h2 data-head={id}>
        <button type="button" className="part-focus" aria-expanded={open} onClick={toggle}>
          <span>{name}</span>
          <small><Spelled text={line} /></small>
          <Icon name="chevronD" size="sm" />
        </button>
      </h2>
      <Grow as="div" className="tp-fold-body" show={open} still={folds.still}>
        {children}
      </Grow>
    </div>
  );
}
