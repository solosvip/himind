// 大标题：折行先落在标点后面；一段太长的在词和词之间折，不把一个词拆到两行。
import { Fragment } from 'react';
import { Words } from '../../topic-page';
import { phrases } from './text';
import './library.css';

/** 一段最多这么多字就整段不拆开 */
const WHOLE = 14;

export function Phrased({ text }: { text: string }) {
  return phrases(text).map((one, i) => (
    <Fragment key={i}>
      {one.length <= WHOLE ? (
        <span className="kb-ph">
          <Words text={one} />
        </span>
      ) : (
        <Words text={one} />
      )}
      <wbr />
    </Fragment>
  ));
}
