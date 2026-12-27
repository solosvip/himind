// 详情工具栏上的小进度：正在翻、「翻译」那一行滚出去了才有（translateWatch.ts）。一颗进度圈加百分之几，点了滑回那一行。
import { CapButton, Capsule, StatusMark } from '../../parts';
import { useTranslateAway } from './translateWatch';
import './translateFlow.css';

export function TranslateBadge() {
  const away = useTranslateAway();
  if (!away) return null;
  return (
    <Capsule className="translate-badge">
      <CapButton label="正在翻译，点按返回开头" onClick={away.back}>
        <StatusMark state="progress" value={away.percent} label="翻译进度" />
        <span className="translate-percent">{away.percent}%</span>
      </CapButton>
    </Capsule>
  );
}
