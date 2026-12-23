// 写成一段字的链接（DESIGN.md「八、零件」：写成一段字的按钮）：长得和一段字的按钮一样（强调色字，悬停加下划线），
// 但它是真链接——外框把点了的 http(s) 链接交给浏览器打开（打开原帖、原文）。只在网页里切换的用一段字的按钮。
import type { AnchorHTMLAttributes } from 'react';
import { cx } from './cx';
import './textLink.css';

export interface TextLinkProps extends AnchorHTMLAttributes<HTMLAnchorElement> {
  href: string;
}

export function TextLink({ className, children, ...rest }: TextLinkProps) {
  return (
    <a {...rest} className={cx('text-link part-focus', className)}>
      {children}
    </a>
  );
}
