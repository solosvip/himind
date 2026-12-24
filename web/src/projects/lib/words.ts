// 那句话怎么折行：一行放得下就一行；放不下、又有逗号的，在逗号后面折；没有逗号的折成差不多长的两行，不把词从中间切开。
// 这里只切：先照中文的逗号、句号切成几段，一段里再切成一个个词（shared 的 wordChunks，知识库的大字也用它），段和词之间才许折（projects.css）。
// 英文本来就只在空格折，不切。
import { wordChunks } from '../../shared';

export const partsOf = (line: string): (readonly string[])[] =>
  /[\u3400-\u9fff]/.test(line) ? line.split(/(?<=[，；。])/).map(wordChunks) : [[line]];
