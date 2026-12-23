// 圆底大图标（DESIGN.md「零件」）：浅灰圆底、22 号灰图标，放在一屏正中那段话的上面——空状态、第一次打开那一屏都用它。
import { Icon, type IconName } from '../../icons';
import './iconBadge.css';

export function IconBadge({ icon }: { icon: IconName }) {
  return (
    <span className="icon-badge">
      <Icon name={icon} size="xl" />
    </span>
  );
}
