// 推文里写成一段字的按钮（视频转文字第 01 张时从「翻译」那一行抽出来）：正文下面的「翻译」「显示原文」、视频下面的「转写」「重试」「展开」。
// 就是 parts 的 Button plain（焦点框、点了还没回话时前面一颗呼吸的点、在做时再点不算），只把字换成推文蓝（DESIGN.md「零件」那一条）。
// 点了不往下交：推文详情里正文上的点击另有用处。
import type { MouseEvent } from 'react';
import { Button, type ButtonProps } from '../../parts';
import './textButton.css';

export function TextButton({ className, onClick, ...rest }: Omit<ButtonProps, 'variant' | 'size' | 'icon'>) {
  return (
    <Button
      {...rest}
      variant="plain"
      className={className ? `tw-text-button ${className}` : 'tw-text-button'}
      onClick={(event: MouseEvent<HTMLButtonElement>) => {
        event.stopPropagation();
        onClick?.(event);
      }}
    />
  );
}
