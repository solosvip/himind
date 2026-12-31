// 一句话从什么改成什么，写成一行：变了的几个字旧的划掉、新的挨着写，别的照样。不在主题页上的也这么画（每日检查那张单子）。
import { Spelled } from '../Spelled';
import { redline } from './placeEdited';
import { Redline } from './Redline';

export function SaidChange({ was, now }: { was: string; now: string }) {
  return redline(was, now).map((one, i) => (one.style === 'edit' ? <Redline key={i} {...one} /> : <Spelled key={i} text={one.text} />));
}
