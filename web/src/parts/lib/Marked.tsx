// 搜到的词标出来（DESIGN.md「三、颜色」c-mark，第 18 张工单）：字底下垫一层淡黄，字的颜色不变。
// 列表行的正文、名字、@账号，搜索结果最上面的作者，搜索面板里提示的名字都用它；没有词时就是原样的字。
import { markParts } from '../../shared';
import './mark.css';

export function Marked({ text, words }: { text: string; words?: readonly string[] }) {
  if (!words?.length) return text;
  return markParts(text, words).map((part, n) => (part.hit ? <mark key={n}>{part.text}</mark> : part.text));
}
