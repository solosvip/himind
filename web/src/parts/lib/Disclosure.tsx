// 展开收起（DESIGN.md「零件」，待定第 35 张：「了解更多」里收起来的「详细信息」）：照 Mac 的展开按钮，强调色的字加一个小箭头，
// 收着时箭头朝右、展开时朝下。用浏览器自带的 details / summary：空格、回车都能开合，读屏念得出开没开。
import type { ReactNode } from 'react';
import { Icon } from '../../icons';
import './disclosure.css';

export function Disclosure({ label, children, className }: { label: string; children: ReactNode; className?: string }) {
  return (
    <details className={className ? `disclosure ${className}` : 'disclosure'}>
      <summary className="disclosure-label part-focus">
        {label}
        <Icon name="chevronR" size="sm" />
      </summary>
      <div className="disclosure-body">{children}</div>
    </details>
  );
}
