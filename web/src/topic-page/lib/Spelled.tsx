// 一段字照原样印出来，只有一条：一个数和它的单位不拆到两行（怎么认在 shared 的 amounts）。正文、依据、名单都经它。
import { amounts } from '../../shared';

export function Spelled({ text }: { text: string }) {
  return amounts(text).map((one, i) => (one.whole ? <span key={i} className="tp-amount">{one.text}</span> : one.text));
}
