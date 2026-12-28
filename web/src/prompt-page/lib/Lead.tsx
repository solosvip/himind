// 文字那一类右边最上面的那句大字：不管长短都占一样高（最长的那句要折几行就是几行），换一条时下面的出处、按钮、全文不跟着跳。
import { Fragment, useLayoutEffect, useRef, useState } from 'react';
import { Words } from '../../parts';
import { hitsIn } from '../../prompts';
import { leadLines } from './leadLines';
import { Hits } from './PromptWords';

/** 大字一行最多几个字（再宽就不好读了，textDesk.css 的 max-width 多留半个字）；估宽窄会差一点，量出来的再让一点。最长的一句几个字（说明书里要的） */
const MOST = 21.3, SPARE = 0.3, LONGEST = 36;

export interface LeadProps {
  /** 换了它，新的一句淡进来 */
  id: number | string;
  text: string;
  terms: readonly string[];
  /** 左右两边一共多宽：变了，重新折行 */
  width: number;
}

export function Lead({ id, text, terms, width }: LeadProps) {
  const lead = useRef<HTMLParagraphElement>(null), [most, setMost] = useState(MOST);
  useLayoutEffect(() => {
    const el = lead.current!;
    setMost(Math.min(MOST, el.clientWidth / parseFloat(getComputedStyle(el).fontSize) - SPARE));
  }, [width]);
  return (
    <p key={id} ref={lead} className="prompt-lead" style={{ minHeight: `${Math.max(2, Math.ceil(LONGEST / Math.floor(most)))}lh` }}>
      {leadLines(text, most).map((line, n) => (
        <Fragment key={n}>
          {n > 0 && <br />}
          {hitsIn(line, terms).length ? <Hits text={line} terms={terms} /> : <Words text={line} />}
        </Fragment>
      ))}
    </p>
  );
}
