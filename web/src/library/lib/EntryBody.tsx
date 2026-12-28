// 条目页中间那一栏题目以下的部分，照这个方向拿来做什么排：知识点一句一句带原话；提示词整段能复制；写作方法先看那两个数；别的就是那几栏。
import { useMemo } from 'react';
import type { Entry, EntryUse, Said, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { MarkdownBody, parseMarkdown, type MarkdownLinks, type MdDoc } from '../../markdown';
import { showToast } from '../../parts';
import { blanks } from '../../shared';
import { Beat } from './Beat';
import { Rate } from './ReadList';
import { facts, filmOf, host, savedRate } from './text';

const STATE = { found: null, changed: '原文已修改', missing: '原文中找不到此句' } as const;

/** 点原话回那条收藏，滚到那一句；原文不在了就不能点 */
type ToSource = ((quote: string) => void) | null;

export function Quotes({ quotes, to }: { quotes: Said['quotes']; to: ToSource }) {
  return quotes.map((quote, i) => {
    const text = quote.now ?? quote.text;
    return (
      <blockquote key={i} className="kb-quote" lang={/[㐀-鿿]/.test(text) ? 'zh' : 'en'}>
        {to && quote.state !== 'missing' ? (
          <button type="button" className="part-focus" onClick={() => to(text)}>
            {text}
          </button>
        ) : (
          <span>{text}</span>
        )}
        {STATE[quote.state] && <small>{STATE[quote.state]}</small>}
      </blockquote>
    );
  });
}

function Claims({ claims, to }: { claims: readonly Said[]; to: ToSource }) {
  const topics = [...new Set(claims.flatMap((one) => (one.topic ? [one.topic.id] : [])))];
  return (
    <ol className="kb-en-says" data-weave-says="">
      {claims.map((one, k) => (
        <li key={one.id}>
          <p data-say="" data-k={k} data-of={one.topic ? topics.indexOf(one.topic.id) : undefined}>
            {one.text}
            <i />
          </p>
          <Quotes quotes={one.quotes} to={to} />
        </li>
      ))}
    </ol>
  );
}

function copyText(shell: WindowShell, text: string): void {
  shell.copyText(text);
  showToast('已复制', { icon: 'copy' });
}

/** 能整段拿走的：头上那一条跟着滚，「复制」一直在手边 */
function Full({ shell, name, text }: { shell: WindowShell; name: string; text: string }) {
  return (
    <section className="kb-full">
      <header>
        <h2>{name}</h2>
        <span>{[...text].length.toLocaleString('en')} 字</span>
        <button type="button" className="kb-take part-focus" onClick={() => copyText(shell, text)}>
          <Icon name="copy" size="sm" />
          <span>复制</span>
        </button>
      </header>
      <pre>{blanks(text).map((piece, i) => (piece.blank ? <mark key={i}>{piece.text}</mark> : piece.text))}</pre>
    </section>
  );
}

/** 正文里能整段拿走的那一栏叫什么：提示词的全文、写作方法的模板 */
const TAKEN: Partial<Record<EntryUse, string>> = { copy: '提示词', read: '模板' };

/** 短栏以外的几栏（一栏一个「## 栏名」）：能拿走的那一栏换成带「复制」的框，别的照 MD 排 */
function Columns({ shell, entry, use, group }: Omit<Props, 'to' | 'groupName'>) {
  const doc = useMemo(() => parseMarkdown(entry.body), [entry.body]);
  const links: MarkdownLinks = {
    url: (url) => shell.openLink(url),
    noteFound: () => false,
    note: () => {},
    section: () => {},
    copy: (text) => copyText(shell, text),
  };
  const part = (key: string, piece: Pick<MdDoc, 'lead' | 'sections'>) => <MarkdownBody key={key} doc={{ ...doc, ...piece }} links={links} />;
  let taken = false;
  const out = doc.sections.map((one) => {
    const name = doc.toc.find((entry) => entry.id === one.id)?.t;
    // 写作方法的第一句已经写成页面上的大字了
    if (use === 'read' && entry.take?.text && name === '第一句') return null;
    const blocks = one.body.flatMap((node) => (node.k === 'code' ? [node.text] : []));
    // 整栏都是代码块才换成框：夹着别的话的照原样排，话不能丢
    if (name !== TAKEN[use] || !blocks.length || blocks.length < one.body.length) return part(one.id, { lead: [], sections: [one] });
    taken = true;
    const title = (i: number) => {
      if (use === 'read') return group ? `「${group}」模板` : '模板';
      return blocks.length > 1 ? `第 ${i + 1} 段` : '全文';
    };
    return blocks.map((text, i) => <Full key={`${one.id}-${i}`} shell={shell} name={title(i)} text={text} />);
  });
  return (
    <>
      {/* 提示词正文里认不出那一栏时，还是要能整段拿走 */}
      {use === 'copy' && !taken && entry.take?.text && <Full shell={shell} name="全文" text={entry.take.text} />}
      {doc.lead.length > 0 && part('lead', { lead: doc.lead, sections: [] })}
      {out}
    </>
  );
}

interface Props {
  shell: WindowShell;
  entry: Entry;
  use: EntryUse;
  /** 这一条归在哪一组（写作方法的内容类型之类） */
  group: string | undefined;
  /** 分组用的那一栏叫什么：题目上面已经写过它，下面那行灰字不再写一遍 */
  groupName?: string;
  to: ToSource;
}

export function EntryBody({ shell, entry, use, group, groupName, to }: Props) {
  const rate = savedRate(entry.item.stats);
  const film = use === 'copy' ? facts(entry) : '';
  const clip = use === 'copy' ? filmOf(entry) : null;
  const url = entry.take?.url;
  const rest = use === 'copy' ? [] : entry.fields.filter((one) => one.name !== groupName);
  return (
    <>
      {film && <p className="kb-en-facts">{film}</p>}
      {clip && <Beat film={clip} />}
      {rest.length > 0 && <p className="kb-en-facts">{rest.map((one) => `${one.name}：${one.text}`).join(' · ')}</p>}
      {url && (
        <p className="kb-en-go">
          <button type="button" className="kb-take part-focus" data-main="" onClick={() => shell.openLink(url)}>
            <Icon name="external" size="sm" />
            <span>打开</span>
          </button>
          <span>{host(url)}</span>
        </p>
      )}
      {use === 'look' && <Claims claims={entry.claims} to={to} />}
      {use === 'read' && rate !== null && <Rate rate={rate} />}
      <Columns shell={shell} entry={entry} use={use} group={group} />
      {use !== 'look' && use !== 'read' && entry.quotes.length > 0 && (
        <section className="kb-en-quotes">
          <h2>原话</h2>
          <Quotes quotes={entry.quotes} to={to} />
        </section>
      )}
    </>
  );
}
