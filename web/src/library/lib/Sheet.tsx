// 知识库列表页、条目页的滚动区：内容从工具栏下面起，底下浮着提问框。
import type { ReactNode } from 'react';
import { AskBox, useSize } from '../../knowledge-tree';
import './library.css';

const ASK = { half: 170, height: 44, fromBottom: 66 };

export function Sheet({ children, hint }: { children: ReactNode; hint: string }) {
  const [ref, size] = useSize();
  return (
    <div className="kb-lib" ref={ref}>
      <div className="kb-lib-scroll">{children}</div>
      {size && <AskBox cx={size.width / 2} stone={{ half: ASK.half, height: ASK.height, top: size.height - ASK.fromBottom }} hint={hint} />}
    </div>
  );
}
