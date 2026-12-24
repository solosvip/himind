// 主题页中间那一栏：题目、一句总结、各种标记几句、查下来有误的、正文、待补充、相关主题、相关条目、更新记录。
import { Fragment, type MouseEvent, type ReactNode } from 'react';
import type { Claim, SourceItem, Topic } from '../../bridge';
import { ClaimMarkIcon, MARK_TIPS, MARK_WORDS, MARKS } from './ClaimMark';
import { EditablePart } from './EditablePart';
import { stopEditing, startEditing, useEditing } from './editing';
import { From } from './From';
import { History } from './History';
import { oneSource, type Part, type TopicPlan } from './plan';
import { cited, type Block, type Piece, type Run } from './prose';
import { TitleInput } from './TitleInput';
import { Words } from './Words';
import type { Run as Change } from './useChange';

export interface Picking {
  picked: string | null;
  onPick(claim: string): void;
}

interface ArticleProps extends Picking {
  topic: Topic;
  plan: TopicPlan;
  now: Date;
  run: Change;
  /** 窗口窄、依据没地方放旁边时，放在点中那一句所在的段落下面 */
  inline: ((claim: Claim) => ReactNode) | null;
  /** 左边那一栏放不下时，来源列在题目下面 */
  below: ReactNode;
  /** 上次更新没做成的那一行 */
  trouble: ReactNode;
  onOpenTopic(id: string): void;
  onOpenItem(item: SourceItem): void;
  onOpenEntry(id: string): void;
  onOpenUrl(url: string): void;
}

function Pieces({ pieces, onOpenUrl }: { pieces: readonly Piece[]; onOpenUrl(url: string): void }) {
  return pieces.map((piece, i) => {
    if (piece.style === 'bold') return <b key={i}>{piece.text}</b>;
    if (piece.style === 'code') return <code key={i}>{piece.text}</code>;
    if (piece.style === 'link') {
      // 用 a 不用按钮：长网址要能在中间换行
      const open = (event: MouseEvent) => {
        event.preventDefault();
        event.stopPropagation();
        onOpenUrl(piece.url!);
      };
      return (
        <a key={i} className="tp-link part-focus" data-bare={piece.text === piece.url || undefined} href={piece.url} title={piece.url} onClick={open}>
          {piece.text}
        </a>
      );
    }
    return <Fragment key={i}>{piece.text}</Fragment>;
  });
}

interface LineProps extends Picking {
  runs: readonly Run[];
  byId: ReadonlyMap<string, Claim>;
  onOpenUrl(url: string): void;
}

/** 一行：出处记号前面那一句带着标记的样子，点句子或点记号都是选它 */
function Line({ runs, byId, picked, onPick, onOpenUrl }: LineProps) {
  return runs.map((run, i) => {
    const claims = run.claims?.flatMap((id) => byId.get(id) ?? []) ?? [];
    const first = claims[0];
    if (!first) return <Pieces key={i} pieces={[...run.body, ...run.tail]} onOpenUrl={onOpenUrl} />;
    // 代码块里拿出来的记号前面没有字，牵线就牵到记号上
    const bare = !run.body.length && !run.tail.length;
    const say = {
      className: 'tp-say',
      'data-mark': first.mark,
      'data-on': claims.some((claim) => claim.id === picked) || undefined,
      // 几个记号跟着同一句的，几个编号都写上：点中后面那个，线也牵得到这一句
      'data-claim': claims.map((claim) => claim.id).join(' '),
      onClick: () => onPick(first.id),
    };
    return (
      <Fragment key={i}>
        {!bare && (
          <span {...say}>
            <Pieces pieces={run.body} onOpenUrl={onOpenUrl} />
          </span>
        )}
        <span className="tp-nb">
          {!bare && (
            <span {...say}>
              <Pieces pieces={run.tail} onOpenUrl={onOpenUrl} />
            </span>
          )}
          {claims.map((claim) => (
            <button
              key={claim.id}
              type="button"
              className="tp-mkb part-focus"
              data-mark={claim.mark}
              data-claim={bare ? claim.id : undefined}
              aria-pressed={picked === claim.id}
              aria-label={`${MARK_WORDS[claim.mark]}：${claim.text}`}
              onClick={() => onPick(claim.id)}
            >
              <ClaimMarkIcon mark={claim.mark} />
            </button>
          ))}
        </span>
      </Fragment>
    );
  });
}

/** 说法一条一条列出来的样子：正文没提到的、没写进正文的（后面带原因）、还没写成正文时的全部 */
function Listed({ claims, picked, onPick }: Picking & { claims: readonly Claim[] }) {
  return (
    <ul className="tp-listed">
      {claims.map((claim) => (
        <li key={claim.id} data-mark={claim.mark}>
          <button type="button" className="part-focus" aria-pressed={picked === claim.id} data-claim={claim.id} onClick={() => onPick(claim.id)}>
            <ClaimMarkIcon mark={claim.mark} />
            <span>
              <span>{claim.text}</span>
              {claim.unused && <small>{claim.unused}</small>}
            </span>
          </button>
        </li>
      ))}
    </ul>
  );
}

/** 一块：普通段、清单、步骤、引用、代码 */
function Chunk({ block, line }: { block: Block; line(runs: readonly Run[]): ReactNode }) {
  const items = () => block.lines.map((runs, i) => <li key={i}>{line(runs)}</li>);
  if (block.kind === 'list') return <ul>{items()}</ul>;
  if (block.kind === 'steps') return <ol start={block.start}>{items()}</ol>;
  if (block.kind === 'quote') {
    return (
      <blockquote>
        {block.lines.map((runs, i) => (
          <p key={i}>{runs.length ? line(runs) : ' '}</p>
        ))}
      </blockquote>
    );
  }
  if (block.kind === 'code') {
    return (
      <>
        <pre>{block.code}</pre>
        {block.lines.map((runs, i) => (
          <p key={i}>{line(runs)}</p>
        ))}
      </>
    );
  }
  return (
    <p>
      {block.lead && <b className="tp-lead">{block.lead}</b>}
      {line(block.lines[0]!)}
    </p>
  );
}

function Paragraph({ part, plan, picked, onPick, onOpenUrl }: Picking & { part: Part; plan: TopicPlan; onOpenUrl(url: string): void }) {
  const line = (runs: readonly Run[]) => <Line runs={runs} byId={plan.byId} picked={picked} onPick={onPick} onOpenUrl={onOpenUrl} />;
  // stale 说的是它引的说法后来变了，不是原文改过
  const waiting = part.by === 'user' ? '引用的说法有变化' : '说法有变化，待更新';
  const tags = [part.by === 'user' && '已编辑', part.stale && waiting].filter(Boolean).join(' · ');
  return (
    <div className="tp-part" data-facet={part.facet ?? undefined}>
      {part.blocks.map((block, i) => (
        <Chunk key={i} block={block} line={line} />
      ))}
      {tags && <small className="tp-tag">{tags}</small>}
      {part.more.length > 0 && <Listed claims={part.more} picked={picked} onPick={onPick} />}
    </div>
  );
}

export function Article(props: ArticleProps) {
  const { topic, plan, now, run, picked, onPick, inline, below } = props;
  const editing = useEditing();
  const rename = async (name: string) => {
    await run({ op: 'edit', id: topic.id, field: 'name', text: name }, { label: '接着改', run: () => startEditing({ kind: 'title', id: topic.id, draft: name }) });
    stopEditing(topic.id);
  };
  const current = picked ? plan.byId.get(picked) : undefined;
  const panel = (claims: readonly string[]) => inline && current && claims.includes(current.id) && inline(current);
  const entries = [
    ...new Map(topic.claims.flatMap((claim) => claim.supports.filter((one) => !one.removed).map((one) => [one.entry, one.title]))),
  ];
  return (
    <article className="tp-art">
      {editing?.kind === 'title' && editing.id === topic.id ? (
        <TitleInput value={topic.name} draft={editing.draft} onSave={(name) => void rename(name)} onCancel={() => stopEditing(topic.id)} />
      ) : (
        <h1 data-walk={topic.id}>
          <Words text={topic.name} />
        </h1>
      )}
      <p className="tp-gist">{topic.line ?? (topic.written ? '' : '这个主题还没有整理成正文，先列出相关的说法和收藏。')}</p>
      <div className="tp-tally">
        {MARKS.map((mark) => {
          const many = topic.claims.filter((claim) => claim.mark === mark).length;
          return (
            many > 0 && (
              <span key={mark} title={MARK_TIPS[mark]} data-mark={mark}>
                <ClaimMarkIcon mark={mark} />
                {MARK_WORDS[mark]} <b>{many}</b>
              </span>
            )
          );
        })}
        {oneSource(topic) && <span className="tp-lone">仅一处来源</span>}
        {topic.editedFields.length > 0 && <span>已编辑</span>}
      </div>
      {below}
      {plan.wrong.length > 0 && (
        <>
          <ul className="tp-wrong">
            {plan.wrong.map((claim) => (
              <li key={claim.id}>
                <button
                  type="button"
                  className="part-focus"
                  aria-pressed={picked === claim.id}
                  aria-label={`${MARK_WORDS.wrong}：${claim.text}，${claim.why}`}
                  onClick={() => onPick(claim.id)}
                >
                  {/* 绿底和牵线只跟着字 */}
                  <s data-claim={claim.id}>{claim.text}</s>
                  <span>{claim.why}</span>
                </button>
              </li>
            ))}
          </ul>
          {panel(plan.wrong.map((claim) => claim.id))}
        </>
      )}
      {props.trouble}
      <div className="tp-rule" />
      {plan.parts.map((part) => (
        <Fragment key={part.id}>
          <EditablePart part={part} topic={topic} run={run}>
            <Paragraph part={part} plan={plan} picked={picked} onPick={onPick} onOpenUrl={props.onOpenUrl} />
          </EditablePart>
          {panel([...part.blocks.flatMap(cited), ...part.more.map((claim) => claim.id)])}
        </Fragment>
      ))}
      {plan.loose.length > 0 && (
        <>
          <h2>说法</h2>
          <Listed claims={plan.loose} picked={picked} onPick={onPick} />
          {panel(plan.loose.map((claim) => claim.id))}
        </>
      )}
      {plan.unused.length > 0 && (
        <>
          <h2>未写入正文</h2>
          <Listed claims={plan.unused} picked={picked} onPick={onPick} />
          {panel(plan.unused.map((claim) => claim.id))}
        </>
      )}
      {!topic.written && topic.sources.length > 0 && (
        <>
          <h2>相关收藏</h2>
          <ul className="tp-raw">
            {topic.sources.map((item) => (
              <li key={item.key}>
                <From item={item} now={now} onOpen={props.onOpenItem} />
                <p>{item.title}</p>
              </li>
            ))}
          </ul>
        </>
      )}
      {topic.gaps.length > 0 && (
        <>
          <h2>待补充</h2>
          <ul className="tp-gaps">
            {topic.gaps.map((gap) => (
              <li key={gap.id}>
                <b>{gap.text}</b>
                <span>{gap.why}</span>
              </li>
            ))}
          </ul>
        </>
      )}
      {topic.related.length > 0 && (
        <>
          <h2>相关主题</h2>
          <ul className="tp-related">
            {topic.related.map((one) => (
              <li key={one.topic.id}>
                <button type="button" className="part-focus" onClick={() => props.onOpenTopic(one.topic.id)}>
                  <b>{one.topic.name}</b>
                  <span>{one.why}</span>
                </button>
              </li>
            ))}
          </ul>
        </>
      )}
      {entries.length > 0 && (
        <>
          <h2>知识库里的相关条目</h2>
          <ul className="tp-entries">
            {entries.map(([id, title]) => (
              <li key={id}>
                <button type="button" className="tp-go part-focus" onClick={() => props.onOpenEntry(id)}>
                  {title}
                </button>
              </li>
            ))}
          </ul>
        </>
      )}
      {topic.history.length > 0 && <History turns={topic.history} now={now} run={run} />}
    </article>
  );
}
