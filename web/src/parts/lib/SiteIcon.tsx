// 网站的图标（网页这条线第 02 张）：普通网页没有作者头像，那个位置放网站自己的图标，方一点、和人的圆头像分开；没有、打不开的放来源的图标。
// 两种都占最小那档头像那么大的一格，一列里有的有图标、有的没有，后面的字照样对齐。
// tile：列表一条左边那一格（界面整理第 05 张），和头像一样 40，方一点的浅灰块、图标在正中——网站图标多半很小，放满会糊。
import { useState, type HTMLAttributes } from 'react';
import { Icon, type IconName } from '../../icons';
import { cx } from './cx';
import { Picture } from './Picture';
import './avatar.css';
import './siteIcon.css';

export interface SiteIconProps extends Omit<HTMLAttributes<HTMLSpanElement>, 'children'> {
  src: string | null;
  /** 网站没有图标时放的 */
  icon: IconName;
  tile?: boolean;
}

export function SiteIcon({ src, icon, tile = false, className, ...rest }: SiteIconProps) {
  const [broken, setBroken] = useState<string | null>(null);
  return (
    <span {...rest} className={cx(tile ? 'avatar avatar-icon site-tile' : 'site-icon', className)} data-size={tile ? 'md' : undefined} aria-hidden>
      {src && broken !== src ? <Picture src={src} onFail={() => setBroken(src)} /> : <Icon name={icon} size="md" />}
    </span>
  );
}
