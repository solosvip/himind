// 知识库的大字：按词折行（切法在 shared 的 wordChunks），一个词不拆到两行。
import { Fragment } from 'react';
import { wordChunks } from '../../shared';

/** 一块这么多字以内不许从中间折；再长的（长网址、长英文）照常折 */
const WHOLE = 12;

export function Words({ text }: { text: string }) {
  return wordChunks(text).map((chunk, i) => {
    const body = chunk.trimEnd();
    return (
      <Fragment key={i}>
        {body.length <= WHOLE ? <span style={{ whiteSpace: 'nowrap' }}>{body}</span> : body}
        {chunk.slice(body.length)}
        <wbr />
      </Fragment>
    );
  });
}
