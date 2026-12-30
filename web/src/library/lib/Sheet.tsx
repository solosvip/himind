// 知识库列表页、条目页的滚动区：内容从工具栏下面起。
import type { ReactNode } from 'react';
import './library.css';

export const Sheet = ({ children }: { children: ReactNode }) => (
  <div className="kb-lib">
    <div className="kb-lib-scroll">{children}</div>
  </div>
);
