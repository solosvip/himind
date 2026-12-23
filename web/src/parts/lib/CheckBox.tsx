// 勾选框（DESIGN.md「零件」，新原型 样式-零件.css 的 check-box）：16 见方、小圆角，没勾是白底一圈细边，勾上是强调色底白勾。
// 只是画出来的样子：点哪里算勾它、读屏软件念什么，由放它的那一行定（那一行是 role="checkbox"）。
import { Icon } from '../../icons';
import './checkBox.css';

// 'mixed' 是勾着一部分（整理备份的全选那个勾）：强调色底、一道白横线。
export function CheckBox({ checked }: { checked: boolean | 'mixed' }) {
  return (
    <span className="check-box" data-on={checked !== false || undefined} aria-hidden="true">
      {checked !== false && <Icon name={checked === 'mixed' ? 'minus' : 'check'} size="sm" />}
    </span>
  );
}
