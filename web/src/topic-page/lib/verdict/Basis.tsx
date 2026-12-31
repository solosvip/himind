// 点着一整条结论时旁边摆什么：没有哪一处原文这么说过，是几句合起来得出的——列出哪几句，每句再点下去看它的依据。
import type { Claim, SourceItem } from '../../../bridge';
import { Icon } from '../../../icons';
import { ClaimMarkIcon, MARK_WORDS } from '../ClaimMark';
import { People } from '../Say';
import { Spelled } from '../Spelled';
import { saidBy } from './bylines';

/** 看着其中一句时，回到这几句 */
export const ToBasis = ({ onOpen }: { onOpen(): void }) => (
  <button type="button" className="tp-to-basis part-focus" onClick={onOpen}>
    <Icon name="back" size="sm" />
    综合
  </button>
);

interface BasisProps {
  claims: readonly Claim[];
  sources: ReadonlyMap<string, SourceItem>;
  now: Date;
  onOpen(claim: string): void;
}

export function Basis({ claims, sources, now, onOpen }: BasisProps) {
  const under = (claim: Claim) => {
    const said = saidBy([claim], sources, now);
    return (
      <small>
        <span>{MARK_WORDS[claim.mark]}</span>
        <span>{said.length ? <People said={said} /> : '未注明出处'}</span>
      </small>
    );
  };
  return (
    <>
      <header>
        <b>综合</b>
        <span>{`由 ${claims.length} 句得来`}</span>
      </header>
      <ol className="tp-basis">
        {claims.map((claim) => (
          <li key={claim.id}>
            <button type="button" className="part-focus" onClick={() => onOpen(claim.id)}>
              <ClaimMarkIcon mark={claim.mark} />
              <span>
                <span><Spelled text={claim.text} /></span>
                {under(claim)}
              </span>
            </button>
          </li>
        ))}
      </ol>
    </>
  );
}
