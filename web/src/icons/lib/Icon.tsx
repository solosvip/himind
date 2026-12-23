// 一个图标：<span class="icon"> 里一个 svg。大小按系统的点号分四档（DESIGN.md「图标」：sm 11、md 13、lg 15、xl 22），
// 数值在令牌里（--icon-sm 这些），这里只给出每个图标在点号 100 时有多宽多高，CSS 乘上点号就是画出来的大小。
// span 本身不定尺寸，由外面的容器把它摆正；颜色跟着字的颜色走（currentColor）。
import type { CSSProperties } from 'react';
import { categorySymbols } from './categorySymbols';
import { logos, logoStroke, logoUnit, symbols } from './symbols';
import './icon.css';

/** 分类图标：给用户的分类挑的那一批（名字前面带 cat-），和界面自己用的分开 */
export type CategoryIconName = keyof typeof categorySymbols;
export type IconName = keyof typeof symbols | keyof typeof logos | CategoryIconName;
export type IconSize = 'sm' | 'md' | 'lg' | 'xl';

export const iconNames = [...Object.keys(symbols), ...Object.keys(logos)] as Exclude<IconName, CategoryIconName>[];

const logoSide = (24 * logoUnit) / 100;

/** 分类图标最宽是点号的几倍：侧栏图标那一列 20、图标 13（--lead-w、--icon-md），再宽就压到后面的名字上 */
const CATEGORY_MAX_W = 1.5;
/** 比这还宽的（山、拼图、自行车……有二十来个）整个按比例缩多少；w 是点号 100 时的宽 */
export const categoryFit = (w: number) => Math.min(1, (CATEGORY_MAX_W * 100) / w);

export function Icon({ name, size = 'md', className }: { name: IconName; size?: IconSize; className?: string }) {
  const classes = className ? `icon ${className}` : 'icon';
  if (name in symbols || name in categorySymbols) {
    const [w, h, d] = name in symbols ? symbols[name as keyof typeof symbols] : categorySymbols[name as CategoryIconName];
    const fit = name in symbols ? 1 : categoryFit(w);
    return (
      <span className={classes} data-size={size}>
        <svg viewBox={`0 0 ${w} ${h}`} style={shape((w / 100) * fit, (h / 100) * fit)} aria-hidden="true">
          <path d={d} fill="currentColor" />
        </svg>
      </span>
    );
  }
  // 平台标志：工具/导出图标.swift 里手画的一小段 svg（仓库里的固定内容，不是外来的）
  return (
    <span className={classes} data-size={size}>
      <svg
        viewBox="0 0 24 24"
        style={shape(logoSide, logoSide)}
        fill="none"
        stroke="currentColor"
        strokeWidth={logoStroke}
        strokeLinecap="round"
        strokeLinejoin="round"
        aria-hidden="true"
        dangerouslySetInnerHTML={{ __html: logos[name as keyof typeof logos] }}
      />
    </span>
  );
}

/** 点号 1 时的宽高（倍数）；icon.css 乘上这一档的点号 */
const shape = (w: number, h: number) => ({ '--icon-w': w, '--icon-h': h }) as CSSProperties;
