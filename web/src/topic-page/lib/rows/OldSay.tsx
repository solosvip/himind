// 不算数了的一句：划掉的字，点了去看原文里的那一句；下面写到哪天为止、为什么，当时是谁哪天说的。
import type { Past } from '../../../bridge';
import { People } from '../Say';
import { Spelled } from '../Spelled';
import { endText, saidOf } from './rows';
import type { Ages } from './ages';

interface OldSayProps extends Pick<Ages, 'now' | 'saidThen' | 'onOpenOriginal'> {
  old: Past;
  /** 跟在现在那一行下面：小名字那一行写着了，写短句；单独站着的写整句 */
  short?: boolean;
  /** 时间线里：哪天、为什么那一条自己写着，只写划掉的字 */
  brief?: boolean;
}

export function OldSay({ old, short = false, brief = false, now, saidThen, onOpenOriginal }: OldSayProps) {
  const from = old.support, words = <s><Spelled text={short ? saidOf(old) : old.text} /></s>, by = saidThen(old);
  return (
    <div className="tp-old" data-wrong={old.state === 'wrong' || undefined}>
      {from && !from.removed ? (
        <button type="button" className="tp-go part-focus" title="查看原文" onClick={() => onOpenOriginal(from.item, old.id)}>
          {words}
        </button>
      ) : (
        words
      )}
      {!brief && (
        <small>
          <span><Spelled text={endText(old, now)} /></span>
          {by.length > 0 && <span><People said={by} /></span>}
        </small>
      )}
    </div>
  );
}
