// 依据栏的末尾：这一句原来是怎么说的，还放在哪几页。依据摆在那一行下面时，「原来」那一行自己写着（改过），这里不再写。
import type { Claim } from '../../../bridge';
import { oldsOf, type Ages } from './ages';
import { OldSay } from './OldSay';
import { PageLinks } from './Under';
import './rows.css';

interface AlsoProps {
  claim: Claim;
  ages: Ages;
  /** 依据摆在那一行下面 */
  inline: boolean;
  onOpenTopic(id: string): void;
}

export function Also({ claim, ages, inline, onOpenTopic }: AlsoProps) {
  const olds = inline ? [] : oldsOf(claim, ages);
  return (
    <>
      {olds.length > 0 && (
        <>
          <h4>原来</h4>
          {olds.map((old) => <OldSay key={old.id} old={old} {...ages} />)}
        </>
      )}
      {claim.also.length > 0 && (
        <>
          <h4>也在这几页</h4>
          <p className="tp-links"><PageLinks pages={claim.also} onOpen={onOpenTopic} /></p>
        </>
      )}
    </>
  );
}
