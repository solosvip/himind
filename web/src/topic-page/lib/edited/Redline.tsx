// 助手刚改过的几个字：旧的划掉，新的挨着写，一起垫一小块底（placeEdited.ts 定画在哪）。只加了字的没有旧的，只去掉字的没有新的。
import type { Piece } from '../prose';
import { Spelled } from '../Spelled';
import './edited.css';

export function Redline({ text, was }: Pick<Piece, 'text' | 'was'>) {
  return (
    <span className="tp-redline">
      {was && <s><Spelled text={was} /></s>}
      {text && <ins><Spelled text={text} /></ins>}
    </span>
  );
}
