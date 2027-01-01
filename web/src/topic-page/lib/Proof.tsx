// 点了一句话，旁边摆出它的依据：先说为什么这么标，再是查过哪几处，最后是收藏里的原话、那句话差在哪。
// 点哪一份的标题进知识库里那一份（没有自己一页的，去看那条收藏的原文、点中这一句），点原话去那条收藏、落到那句话上。
import type { ReactNode } from 'react';
import type { Check, Claim, Quote, SourceItem, Support } from '../../bridge';
import { Icon } from '../../icons';
import { dateText, dayDate } from '../../shared';
import { FAULT_WORDS } from './ClaimMark';
import { From } from './From';
import { withDates } from './prose';
import { host, ROLE_WORDS } from './sites';
import { Spelled } from './Spelled';

/** 原话现在的样子；原文里已经找不到的没法标 */
const quoteText = (quote: Quote): string | undefined => (quote.state === 'missing' ? undefined : (quote.now ?? quote.text));

const RELATION = { same: null, adds: '补充', against: '相反' } as const;

/** 一句原话：点了去那条收藏、落到那句话上。外文的先写中文意思，原话淡一档跟在下面 */
function Said({ quote, to }: { quote: Quote; to: ((quote: string) => void) | null }) {
  const text = quoteText(quote);
  return (
    <p>
      {to && text ? (
        <button type="button" className="tp-go part-focus" onClick={() => to(text)}>
          <Spelled text={quote.zh ?? text} />
        </button>
      ) : (
        <Spelled text={quote.zh ?? quote.now ?? quote.text} />
      )}
      {quote.zh && <small lang="en">{quote.now ?? quote.text}</small>}
      {quote.state === 'changed' && <small>原文已修改</small>}
      {quote.state === 'missing' && <small>原文中找不到此句</small>}
    </p>
  );
}

/** 查过的几处：那一页怎么说的，叫什么、是出处还是第三方。都是同一天查的，日子只写在标题上 */
function Checked({ checked, now, onOpenUrl }: { checked: readonly Check[]; now: Date; onOpenUrl(url: string): void }) {
  const day = (one: Check) => dateText(dayDate(one.on), now);
  const same = new Set(checked.map((one) => one.on)).size === 1;
  return (
    <>
      <h4>{same ? `${day(checked[0]!)}查证` : '查证'}</h4>
      <ul>
        {/* 同一个网址会查出两三句，key 带上第几个 */}
        {checked.map((one, i) => (
          <li key={`${i} ${one.url}`}>
            <p title={one.quote && one.quote !== one.says ? `原话：${one.quote}` : undefined}>
              <Spelled text={one.quote === one.says ? one.says : withDates(one.says, now)} />
            </p>
            <button type="button" className="tp-from part-focus" title={one.url} onClick={() => onOpenUrl(one.url)}>
              <Icon name="globe" size="sm" />
              <span>
                {one.name ?? host(one.url)}
                {/* 名字长了折行，这几个字跟在最后一个字后面；中间那一格单独放一格空，折到下一行开头不留空 */}
                <i> </i>
                <time>{[one.role && ROLE_WORDS[one.role], !same && day(one)].filter(Boolean).join(' · ')}</time>
              </span>
            </button>
          </li>
        ))}
      </ul>
    </>
  );
}

interface ProofProps {
  claim: Claim;
  sources: ReadonlyMap<string, SourceItem>;
  now: Date;
  onOpenItem(item: SourceItem, quote?: string): void;
  onOpenEntry(id: string): void;
  /** 看那条收藏的原文，点中树上的这一句 */
  onOpenOriginal(item: string, claim: string): void;
  onOpenUrl(url: string): void;
  /** 最上面那一行：标记和能改的几样 */
  head: ReactNode;
  /** 从一条结论里点开的，页上没写着这句话：先把它写出来 */
  spelled: boolean;
  /** 最底下：原来是怎么说的，还放在哪几页 */
  more: ReactNode;
}

export function Proof({ claim, sources, now, head, more, spelled, onOpenItem, onOpenEntry, onOpenOriginal, onOpenUrl }: ProofProps) {
  // 说的是原来那句的，下面「原来」里列着
  const supports = claim.was.length ? claim.supports.filter((support) => !support.was) : claim.supports;
  const from = new Set(supports.map((support) => support.item)).size;
  // 照一行写的，改过的字就在那一行里
  const edited = claim.editedFields.includes('text') && !claim.row;
  return (
    <>
      {head}
      {(spelled || edited) && <p className="tp-why"><Spelled text={claim.text} /></p>}
      <p className="tp-why"><Spelled text={withDates(claim.why, now)} /></p>
      {claim.checked.length > 0 && <Checked checked={claim.checked} now={now} onOpenUrl={onOpenUrl} />}
      {from > 0 && <h4>{`来自 ${from} 条收藏`}</h4>}
      {supports.map((support: Support) => {
        const item = sources.get(support.item);
        const to = item?.state === 'here' && item.id !== null ? (quote: string) => onOpenItem(item, quote) : null;
        const first = support.quotes.map(quoteText).find(Boolean);
        return (
          <blockquote key={support.claim} data-removed={support.removed || undefined}>
            <b className="tp-entry">
              {support.removed ? (
                support.title
              ) : (
                <button
                  type="button"
                  className="tp-go part-focus"
                  onClick={() => (support.onTree ? onOpenOriginal(support.item, claim.id) : onOpenEntry(support.entry))}
                >
                  {support.title}
                </button>
              )}
              {RELATION[support.relation] && <small data-relation={support.relation}>{RELATION[support.relation]}</small>}
              {support.removed && <small>已移出知识库</small>}
            </b>
            {support.quotes.map((quote, i) => (
              <Said key={i} quote={quote} to={to} />
            ))}
            {support.fault && (
              <p className="tp-fault">
                <b>{FAULT_WORDS[support.fault]}</b>
                <Spelled text={withDates(support.note ?? '', now)} />
              </p>
            )}
            {support.stake && <p className="tp-stake"><Spelled text={support.stake} /></p>}
            {item && <From item={item} now={now} onOpen={(one) => onOpenItem(one, first)} />}
          </blockquote>
        );
      })}
      {more}
    </>
  );
}
