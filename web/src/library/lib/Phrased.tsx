// 大标题：折行落在标点后面；一段太长的照常折。
import { Fragment } from 'react';
import { phrases } from './text';
import './library.css';

/** 一段最多这么多字就整段不拆开 */
const WHOLE = 14;

export function Phrased({ text }: { text: string }) {
  return phrases(text).map((one, i) => (
    <Fragment key={i}>
      {one.length <= WHOLE ? <span className="kb-ph">{one}</span> : one}
      <wbr />
    </Fragment>
  ));
}
