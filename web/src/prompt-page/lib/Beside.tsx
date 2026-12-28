// 墙上一格，名字后面跟着的一句：几秒、什么模型，出自哪个合集。地方不够先短它；短得只剩一两个字，看不懂的整句不写。
import type { ReactNode } from 'react';
import './beside.css';

interface BesideProps {
  children: ReactNode;
  /** 是一个名字：至少露得出几个字才写 */
  named?: boolean;
  /** 是搜到的一段原文 */
  note?: boolean;
}

export const Beside = ({ children, named, note }: BesideProps) => (
  <span className="prompt-beside" data-named={named || undefined} data-note={note || undefined}>
    <span>{children}</span>
  </span>
);
