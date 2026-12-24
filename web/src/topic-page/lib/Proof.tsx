// 点了一句话，旁边摆出它的依据：从哪几条收藏来、原话、为什么这么标、查证过哪里。
// 点哪一份的标题进知识库里那一份，点原话去那条收藏、落到那句话上。
import type { ReactNode } from 'react';
import type { Claim, Quote, SourceItem, Support } from '../../bridge';
import { Icon } from '../../icons';
import { dateText, dayDate } from '../../shared';
import { From } from './From';
import { quoteText } from './quoteIn';

const RELATION = { same: null, adds: '补充', against: '相反' } as const;

const host = (url: string) => url.replace(/^https?:\/\/(www\.)?/, '').split('/')[0]!;

function Said({ quote, to }: { quote: Quote; to: ((quote: string) => void) | null }) {
  const text = quoteText(quote);
  return (
    <p>
      {to && text ? (
        <button type="button" className="tp-go part-focus" onClick={() => to(text)}>
          {text}
        </button>
      ) : (
        (quote.now ?? quote.text)
      )}
      {quote.state === 'changed' && <small>原文已修改</small>}
      {quote.state === 'missing' && <small>原文中找不到此句</small>}
    </p>
  );
}

interface ProofProps {
  claim: Claim;
  sources: ReadonlyMap<string, SourceItem>;
  now: Date;
  onOpenItem(item: SourceItem, quote?: string): void;
  onOpenEntry(id: string): void;
  onOpenUrl(url: string): void;
  /** 最上面那一行：标记和能改的几样 */
  head: ReactNode;
}

export function Proof({ claim, sources, now, head, onOpenItem, onOpenEntry, onOpenUrl }: ProofProps) {
  const from = new Set(claim.supports.map((support) => support.item)).size;
  return (
    <>
      {head}
      {claim.editedFields.includes('text') && <p className="tp-why">{claim.text}</p>}
      {from > 0 && <h4>{`来自 ${from} 条收藏`}</h4>}
      {claim.supports.map((support: Support) => {
        const item = sources.get(support.item);
        const to = item?.state === 'here' && item.id !== null ? (quote: string) => onOpenItem(item, quote) : null;
        const first = support.quotes.map(quoteText).find(Boolean);
        return (
          <blockquote key={support.claim} data-removed={support.removed || undefined}>
            <b className="tp-entry">
              {support.removed ? (
                support.title
              ) : (
                <button type="button" className="tp-go part-focus" onClick={() => onOpenEntry(support.entry)}>
                  {support.title}
                </button>
              )}
              {RELATION[support.relation] && <small data-relation={support.relation}>{RELATION[support.relation]}</small>}
              {support.removed && <small>已移出知识库</small>}
            </b>
            {support.quotes.map((quote, i) => (
              <Said key={i} quote={quote} to={to} />
            ))}
            {support.stake && <p className="tp-stake">{support.stake}</p>}
            {item && <From item={item} now={now} onOpen={(one) => onOpenItem(one, first)} />}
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
