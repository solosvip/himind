// 点了一句话，旁边摆出它的依据：从哪几条收藏来、原话、为什么这么标、查证过哪里。
import type { Claim, Quote, SourceItem, Support } from '../../bridge';
import { Icon } from '../../icons';
import { dateText, dayDate } from '../../shared';
import { ClaimMarkIcon, MARK_WORDS } from './ClaimMark';
import { From } from './From';

const RELATION = { same: null, adds: '补充', against: '相反' } as const;

const host = (url: string) => url.replace(/^https?:\/\/(www\.)?/, '').split('/')[0]!;

function Said({ quote }: { quote: Quote }) {
  return (
    <p>
      {quote.now ?? quote.text}
      {quote.state === 'changed' && <small>原文后来改过</small>}
      {quote.state === 'missing' && <small>原文里已经没有这句</small>}
    </p>
  );
}

interface ProofProps {
  claim: Claim;
  sources: ReadonlyMap<string, SourceItem>;
  now: Date;
  onOpenItem(item: SourceItem): void;
  onOpenUrl(url: string): void;
}

export function Proof({ claim, sources, now, onOpenItem, onOpenUrl }: ProofProps) {
  const from = new Set(claim.supports.map((support) => support.item)).size;
  return (
    <>
      <header data-mark={claim.mark}>
        <ClaimMarkIcon mark={claim.mark} />
        <b>{MARK_WORDS[claim.mark]}</b>
        <span>{claim.kind}</span>
      </header>
      {from > 0 && <h4>{`来自 ${from} 条收藏`}</h4>}
      {claim.supports.map((support: Support) => {
        const item = sources.get(support.item);
        return (
          <blockquote key={support.claim} data-removed={support.removed || undefined}>
            <b className="tp-entry">
              {support.title}
              {RELATION[support.relation] && <small data-relation={support.relation}>{RELATION[support.relation]}</small>}
              {support.removed && <small>已移出知识库</small>}
            </b>
            {support.quotes.map((quote, i) => (
              <Said key={i} quote={quote} />
            ))}
            {support.stake && <p className="tp-stake">{support.stake}</p>}
            {item && <From item={item} now={now} onOpen={onOpenItem} />}
          </blockquote>
        );
      })}
      <h4>依据</h4>
      <p className="tp-why">{claim.why}</p>
      {claim.checked.length > 0 && (
        <>
          <h4>查证</h4>
          <ul>
            {/* 同一个网址会查出两三句，key 带上第几个 */}
            {claim.checked.map((one, i) => (
              <li key={`${i} ${one.url}`}>
                <p>{one.says}</p>
                <button type="button" className="tp-from part-focus" title={one.url} onClick={() => onOpenUrl(one.url)}>
                  <Icon name="globe" size="sm" />
                  <span>{host(one.url)}</span>
                  <time>{dateText(dayDate(one.on), now)}</time>
                </button>
              </li>
            ))}
          </ul>
        </>
      )}
    </>
  );
}
