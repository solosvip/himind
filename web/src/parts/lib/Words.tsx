// 大字、标题按词折行：一个词不拆到两行，标点不落到行首（怎么切在 shared 的 wordChunks）。
// 后面跟着的空格放在外面：包在不许折的那一截里，浏览器在空格那儿也不折，一句英文会一直顶出去。
// 两截中间不写 <wbr>：不许折的字后面跟着它，Mac 自带的引擎排成几行差不多长时，会把一个词在上一行末尾、下一行开头各画一遍。
import { Fragment } from 'react';
import { wordChunks } from '../../shared';

/** 一块这么多字以内不从中间折；再长的（长网址、长英文）照常折 */
const WHOLE = 12;

export function Words({ text }: { text: string }) {
  return wordChunks(text).map((chunk, n) => {
    const word = chunk.trimEnd();
    return (
      <Fragment key={n}>
        {word.length <= WHOLE ? <span style={{ whiteSpace: 'nowrap' }}>{word}</span> : word}
        {chunk.slice(word.length)}
      </Fragment>
    );
  });
}
