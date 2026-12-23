// 头像（DESIGN.md「八、零件」）：照片是圆的；没照片（还没下好、下不成）用低饱和的单字头像，六种底色按 seed 轮着用，
// 同一个人永远是同一种；没有作者的（只存了链接、自己拖进来的文件）放一个方一点的图标块（给 icon）。五档大小：xs 20（一行小字旁）、sm 38（工具栏里）、md 40（名字加 @账号两行）、lg 56（作者卡）、xl 88（作者主页）。
import { useState, type HTMLAttributes } from 'react';
import { Icon, type IconName } from '../../icons';
import { cx } from './cx';
import { Picture } from './Picture';
import './avatar.css';

export type AvatarSize = 'xs' | 'sm' | 'md' | 'lg' | 'xl';

export interface AvatarProps extends Omit<HTMLAttributes<HTMLSpanElement>, 'children'> {
  /** 照片的地址；null 是没有照片 */
  src: string | null;
  /** 显示名字：单字头像取它的头一两个字 */
  name: string;
  /** 挑底色用的（同一个人不变的东西，比如账号）；不写就用名字 */
  seed?: string;
  size?: AvatarSize;
  /** 没有作者：不画照片和单字，放这个图标（方一点的块，和人的圆头像分开） */
  icon?: IconName;
}

export function Avatar({ src, name, seed = name, size = 'md', icon, className, ...rest }: AvatarProps) {
  const [broken, setBroken] = useState<string | null>(null);
  if (icon) {
    return (
      <span {...rest} className={cx('avatar avatar-icon', className)} data-size={size} aria-hidden>
        {/* 图标多大跟着块走（avatar.css），这里的一档只是没套上样式时的样子 */}
        <Icon name={icon} size="lg" />
      </span>
    );
  }
  if (src && broken !== src) {
    return <Picture {...rest} className={cx('avatar', className)} data-size={size} src={src} onFail={() => setBroken(src)} aria-hidden />;
  }
  const letters = initials(name);
  return (
    <span {...rest} className={cx('avatar avatar-mono', className)} data-size={size} data-tone={tone(seed)} data-letters={[...letters].length} aria-hidden>
      {letters}
    </span>
  );
}

/** 单字头像写什么：英文名取头两个词的首字母（大写），别的取第一个字 */
export function initials(name: string): string {
  const words = name.trim().split(/\s+/).filter(Boolean);
  if (words.length === 0) return '?';
  if (/^[A-Za-z]/.test(words[0]!)) {
    return words
      .slice(0, 2)
      .filter((word) => /^[A-Za-z]/.test(word))
      .map((word) => word[0]!.toUpperCase())
      .join('');
  }
  return [...words[0]!][0]!;
}

/** 六种底色里挑一种：同一个 seed 永远同一种 */
export function tone(seed: string): number {
  let hash = 0;
  for (const char of seed) hash = (hash * 31 + char.codePointAt(0)!) >>> 0;
  return hash % 6;
}
