// 主题页中间那一栏：题目、一句总结、一句一片的叶子、查下来有误的、一节一节的正文、待补充、相关主题、相关条目、更新记录。
import { Fragment, type ReactNode } from 'react';
import type { Claim, Topic } from '../../bridge';
import { Chunk } from './Chunk';
import { ClaimMarkIcon, MARK_WORDS } from './ClaimMark';
import { EditablePart } from './EditablePart';
import { stopEditing, startEditing, useEditing } from './editing';
import { From } from './From';
import { History } from './History';
import { entriesOf, HEADS } from './outline';
import { blockOf, chunkOf, type Chosen, type Part, type TopicPlan } from './plan';
import { withDates } from './prose';
import type { Picking } from './Say';
import { lookOf, type Fresh } from './steps/steps';
import { TitleInput } from './TitleInput';
import { Twig } from './Twig';
import { Words } from './Words';
import type { Run as Change } from './useChange';

interface ArticleProps {
  topic: Topic;
  plan: TopicPlan;
  now: Date;
  run: Change;
  chosen: Chosen | null;
  /** 一步步看时，这一步动到了哪几句：不能改字，点一句回到整页。看着整页是 null */
  fresh: ReadonlyMap<string, Fresh> | null;
  onPick(chosen: Chosen): void;
  /** 去页上那一句 */
  onGo(claim: string): void;
  /** 窗口窄、依据没地方放旁边时，放在点中的那一块（那一段、那张表）下面 */
  inline: ((claim: Claim) => ReactNode) | null;
  /** 左边那一栏放不下时，来源列在题目下面 */
  below: ReactNode;
  /** 上次更新没做成的那一行 */
  trouble: ReactNode;
  onCopy(text: string): void;
  onOpenTopic(id: string): void;
  /** 看这条收藏的原文 */
  onOpenOriginal(key: string): void;
  onOpenEntry(id: string): void;
  onOpenUrl(url: string): void;
}

/** 说法一条一条列出来的样子：正文没提到的、没写进正文的（后面带原因）、还没写成正文时的全部 */
function Listed({ claims, at, picked, fresh, onPick }: Pick<Picking, 'picked' | 'fresh' | 'onPick'> & { claims: readonly Claim[]; at: string }) {
  return (
    <ul className="tp-listed">
      {claims.map((claim, i) => (
        <li key={claim.id} data-mark={claim.mark}>
          <button
            type="button"
            className="part-focus"
            aria-pressed={picked === claim.id}
            data-claim={claim.id}
            data-spot={`${at}.${i}`}
            data-fresh={lookOf([claim.id], fresh)}
            onClick={() => onPick({ claim: claim.id, spot: `${at}.${i}` })}
          >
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

interface ParagraphProps extends Picking {
  part: Part;
  /** 依据摆在第几块下面；不摆在这一段里的是 null */
  proof: { after: number; panel: ReactNode } | null;
  onCopy(text: string): void;
}

function Paragraph({ part, proof, onCopy, ...picking }: ParagraphProps) {
  // stale 说的是它引的说法后来变了，不是原文改过
  const waiting = part.by === 'user' ? '引用的说法有变化' : '说法有变化，待更新';
  const tags = picking.fresh ? '' : [part.by === 'user' && '已编辑', part.stale && waiting].filter(Boolean).join(' · ');
  return (
    <div className="tp-part">
      {part.blocks.map((block, i) => (
        <Fragment key={i}>
          <Chunk block={block} at={`${part.id}.${i}`} onCopy={onCopy} {...picking} />
          {proof?.after === i && proof.panel}
        </Fragment>
      ))}
      {tags && <small className="tp-tag">{tags}</small>}
      {part.more.length > 0 && <Listed claims={part.more} at={`${part.id}.more`} {...picking} />}
      {proof?.after === part.blocks.length && proof.panel}
    </div>
  );
}

export function Article(props: ArticleProps) {
  const { topic, plan, now, run, chosen, fresh, onPick, onGo, onOpenUrl, inline, below } = props;
  const editing = useEditing();
  const rename = async (name: string) => {
    await run({ op: 'edit', id: topic.id, field: 'name', text: name }, { label: '接着改', run: () => startEditing({ kind: 'title', id: topic.id, draft: name }) });
    stopEditing(topic.id);
  };
  const current = chosen && plan.byId.get(chosen.claim), home = chosen && inline ? blockOf(plan, chosen) : null;
  /** 点着的那一处在这一组里，就接着摆依据 */
  const panel = (id: string) => inline && current && home === id && inline(current);
  const proofIn = (part: Part) => (chosen && home === part.id ? { after: chunkOf(part, chosen), panel: panel(part.id) } : null);
  const picking: Picking = { byId: plan.byId, picked: chosen?.claim ?? null, fresh, onPick, onOpenUrl };
  const entries = entriesOf(topic);
  return (
    <article className="tp-art">
      {editing?.kind === 'title' && editing.id === topic.id ? (
        <TitleInput value={topic.name} draft={editing.draft} onSave={(name) => void rename(name)} onCancel={() => stopEditing(topic.id)} />
      ) : (
        <h1 data-walk={topic.id}>
          <Words text={topic.name} />
        </h1>
      )}
      <p className="tp-gist">{topic.line ? withDates(topic.line, now) : topic.written ? '' : '这个主题还没有整理成正文，先列出相关的说法和收藏。'}</p>
      <Twig {...{ topic, plan, fresh, onGo }} picked={picking.picked} />
      {below}
      {plan.wrong.length > 0 && (
        <>
          <ul className="tp-wrong">
            {plan.wrong.map((claim, i) => (
              <li key={claim.id}>
                <button
                  type="button"
                  className="part-focus"
                  aria-pressed={picking.picked === claim.id}
                  aria-label={`${MARK_WORDS.wrong}：${claim.text}，${claim.why}`}
                  onClick={() => onPick({ claim: claim.id, spot: `wrong.${i}` })}
                >
                  {/* 绿底和牵线只跟着字 */}
                  <s data-claim={claim.id} data-spot={`wrong.${i}`} data-fresh={lookOf([claim.id], fresh)}>
                    {claim.text}
                  </s>
                  <span>{claim.why}</span>
                </button>
              </li>
            ))}
          </ul>
          {panel('wrong')}
        </>
      )}
      {props.trouble}
      {plan.sections.map((section, i) => (
        <section key={section.facet ?? `own-${i}`} className="tp-sec" data-facet={section.facet ?? undefined} data-use={section.use ?? undefined}>
          {section.name && <h2 data-head={section.facet}>{section.name}</h2>}
          {section.parts.map((part) => {
            const body = <Paragraph key={part.id} part={part} proof={proofIn(part)} onCopy={props.onCopy} {...picking} />;
            return fresh ? body : <EditablePart key={part.id} {...{ part, topic, run }}>{body}</EditablePart>;
          })}
        </section>
      ))}
      {plan.loose.length > 0 && (
        <>
          <h2 data-head="loose">{HEADS.loose}</h2>
          <Listed claims={plan.loose} at="loose" {...picking} />
          {panel('loose')}
        </>
      )}
      {plan.unused.length > 0 && (
        <>
          <h2 data-head="unused">{HEADS.unused}</h2>
          <Listed claims={plan.unused} at="unused" {...picking} />
          {panel('unused')}
        </>
      )}
      {!topic.written && topic.sources.length > 0 && (
        <>
          <h2 data-head="raw">{HEADS.raw}</h2>
          <ul className="tp-raw">
            {topic.sources.map((item) => (
              <li key={item.key}>
                <From item={item} now={now} onOpen={() => props.onOpenOriginal(item.key)} always />
                <p>{item.title}</p>
              </li>
            ))}
          </ul>
        </>
      )}
      {topic.gaps.length > 0 && (
        <>
          <h2 data-head="gaps">{HEADS.gaps}</h2>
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
          <h2 data-head="related">{HEADS.related}</h2>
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
          <h2 data-head="entries">{HEADS.entries}</h2>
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
