// 主题页中间那一栏：题目、一句总结、一句一片的叶子、查下来有误的、一节一节的正文、相关资源、待补充、相关主题、更新记录。
// 开头写了结论的（verdict/）：先是什么情况选什么、常见误解、待补充，叶子排在它们下面，其余各节收成一行一节（fold/Folded.tsx）。
import { Fragment, type ReactNode } from 'react';
import type { Claim, Topic } from '../../bridge';
import { Words } from '../../parts';
import { dateText } from '../../shared';
import { Chunk } from './Chunk';
import { ClaimMarkIcon } from './ClaimMark';
import { EditablePart } from './EditablePart';
import { stopEditing, startEditing, useEditing } from './editing';
import { Folded, type Folds } from './fold/Folded';
import type { Wrongs } from './fold/useFolds';
import { From } from './From';
import { History } from './History';
import { HEADS } from './outline';
import { blockOf, briefOf, chunkOf, toldIn, type Chosen, type Part, type Section, type TopicPlan } from './plan';
import { withDates } from './prose';
import { Gone } from './rows/Gone';
import { TimeLine } from './rows/TimeLine';
import { Aka, Under } from './rows/Under';
import { Pieces, type Picking } from './Say';
import { Shots } from './shots/Shots';
import { Spelled } from './Spelled';
import { lookOf, type Fresh } from './steps/steps';
import { TitleInput } from './TitleInput';
import { Together } from './together/Together';
import { Twig } from './Twig';
import type { Run as Change } from './useChange';
import { Uses } from './uses/Uses';
import { Wrong } from './Wrong';
import './verdict/verdict.css';

interface ArticleProps {
  topic: Topic;
  plan: TopicPlan;
  /** 正文哪几处后面写是谁说的；老的页是 null */
  by: Picking['by'];
  /** 以前是怎么说的；一步步看时是 null */
  ages: Picking['ages'];
  now: Date;
  run: Change;
  chosen: Chosen | null;
  /** 一步步看时，这一步动到了哪几句：不能改字，点一句回到整页。看着整页是 null */
  fresh: ReadonlyMap<string, Fresh> | null;
  onPick(chosen: Chosen): void;
  /** 去页上那一句 */
  onGo(claim: string): void;
  /** 滑到最近变化、整理时的选择那一节 */
  onHead(key: string): void;
  /** 各节收着，哪几节展开了；不收的是 null */
  folds: (Folds & { all: boolean; onAll(): void }) | null;
  /** 有误的几句太多时收着，展开了没有 */
  wrongs: Wrongs;
  /** 窗口窄、依据没地方放旁边时，放在点中的那一块（那一段、那张表）下面 */
  inline: ((claim: Claim) => ReactNode) | null;
  /** 左边那一栏放不下时，来源列在题目下面 */
  below: ReactNode;
  /** 上次更新没做成的那一行 */
  trouble: ReactNode;
  /** 助手刚改过的一处，没有哪一句好跟着的：写在哪一段下面；说的是这一页自己的（part 是 null）写在题目下面 */
  note: { part: string | null; card: ReactNode } | null;
  /** said：复制好了说哪句话 */
  onCopy(text: string, said?: string): void;
  onOpenTopic(id: string): void;
  /** 看这条收藏的原文 */
  onOpenOriginal(key: string): void;
  onOpenEntry(id: string): void;
  onOpenUrl(url: string): void;
}

interface ListedProps extends Pick<Picking, 'picked' | 'fresh' | 'onPick' | 'onOpenUrl'>, Pick<TopicPlan, 'redrawn'> {
  claims: readonly Claim[];
  at: string;
}

/** 说法一条一条列出来的样子：正文没提到的、没写进正文的（后面带原因）、还没写成正文时的全部 */
function Listed({ claims, at, redrawn, picked, fresh, onPick, onOpenUrl }: ListedProps) {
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
              <span>{redrawn?.claim === claim.id ? <Pieces pieces={redrawn.pieces} onOpenUrl={onOpenUrl} /> : <Spelled text={claim.text} />}</span>
              {claim.unused && <small><Spelled text={claim.unused} /></small>}
            </span>
          </button>
        </li>
      ))}
    </ul>
  );
}

interface ParagraphProps extends Picking, Pick<TopicPlan, 'redrawn'> {
  part: Part;
  /** 依据摆在第几块下面；不摆在这一段里的是 null */
  proof: { after: number; panel: ReactNode } | null;
  /** 第几块不用画：收成一行时，那一句已经写在名字后面 */
  told: number;
  onCopy(text: string): void;
}

function Paragraph({ part, proof, told, redrawn, onCopy, ...picking }: ParagraphProps) {
  // stale 说的是它引的说法后来变了，不是原文改过
  const waiting = part.by === 'user' ? '引用的说法有变化' : '说法有变化，待更新';
  const tags = picking.fresh ? '' : [part.by === 'user' && (part.own ? '你写的' : '已编辑'), part.stale && waiting].filter(Boolean).join(' · ');
  return (
    <div className="tp-part">
      {part.blocks.map((block, i) => i !== told && (
        <Chunk key={i} block={block} at={`${part.id}.${i}`} proof={proof?.after === i ? proof.panel : null} onCopy={onCopy} {...picking} />
      ))}
      {tags && <small className="tp-tag">{tags}</small>}
      {part.more.length > 0 && <Listed claims={part.more} at={`${part.id}.more`} {...{ redrawn }} {...picking} />}
      {proof?.after === part.blocks.length && proof.panel}
    </div>
  );
}

/** 页上从上到下的几样，先后照这一页有没有结论排 */
export function Article(props: ArticleProps) {
  const { topic, plan, by, ages, now, run, chosen, fresh, folds, note, onPick, onGo, onOpenUrl, inline, below } = props, { redrawn } = plan;
  const renaming = useEditing('title', topic.id);
  const rename = async (name: string) => {
    await run({ op: 'edit', id: topic.id, field: 'name', text: name }, { label: '接着改', run: () => startEditing({ kind: 'title', id: topic.id, draft: name }) });
    stopEditing('title', topic.id);
  };
  const current = chosen && plan.byId.get(chosen.claim), home = chosen && inline ? blockOf(plan, chosen) : null;
  /** 点着的那一处在这一组里，就接着摆依据 */
  const panel = (id: string) => inline && current && home === id && inline(current);
  const proofIn = (part: Part) => (chosen && home === part.id ? { after: chunkOf(part, chosen), panel: panel(part.id) } : null);
  // 点着的是一整条结论时，别处同一句话不跟着亮
  const picked = chosen && !chosen.whole ? chosen.claim : null;
  const picking: Picking = { byId: plan.byId, picked, pickedAt: chosen?.spot ?? null, fresh, by, ages, onPick, onOpenUrl };

  /** 有节题的一节；各节收着时连里面的收成一行，line 是收着时写的那一句 */
  const headed = (id: string, name: string, line: string, children: ReactNode) =>
    folds ? (
      <Folded key={id} {...{ id, name, line, folds }}>
        {children}
      </Folded>
    ) : (
      <Fragment key={id}>
        <h2 data-head={id}>{name}</h2>
        {children}
      </Fragment>
    );
  const written = (section: Section, i: number) => {
    const { facet, name, use, parts, gone } = section;
    const body = [...parts.map((part) => {
      const told = folds && part === parts[0] ? toldIn(section) : -1;
      const paragraph = <Paragraph key={part.id} part={part} proof={proofIn(part)} {...{ told, redrawn }} onCopy={props.onCopy} {...picking} />;
      // 一行一件事的一句一句改，不整段改
      const whole = fresh || part.blocks[0]?.kind === 'rows' ? paragraph : <EditablePart key={part.id} {...{ part, topic, run }}>{paragraph}</EditablePart>;
      return note?.part === part.id ? <Fragment key={part.id}>{whole}{note.card}</Fragment> : whole;
    }), ages && gone.length > 0 && <Gone key="gone" olds={gone} ages={ages} />];
    return (
      <section key={facet ?? `own-${i}`} className="tp-sec" data-facet={facet ?? undefined} data-use={use ?? undefined}>
        {use === 'myths' && <h3 className="tp-label" data-head={facet}>{name}</h3>}
        {name && use !== 'myths' ? headed(facet!, name, briefOf(section), body) : body}
      </section>
    );
  };
  const judged = folds ? plan.sections.filter((one) => one.use === 'verdict' || one.use === 'myths') : [];
  const twig = <Twig {...{ topic, plan, fresh, onGo }} picked={picking.picked} />;
  const wrong = <Wrong claims={plan.wrong} {...props.wrongs} {...{ picked, fresh, onPick }} under={panel('wrong')} />;
  const gaps = (
    <ul className="tp-gaps">
      {topic.gaps.map((gap) => (
        <li key={gap.id}>
          <b><Spelled text={gap.text} /></b>
          <span><Spelled text={gap.why} /></span>
        </li>
      ))}
    </ul>
  );
  return (
    <article className="tp-art" data-judged={plan.judged || undefined}>
      {renaming ? (
        <TitleInput value={topic.name} draft={renaming.draft} onSave={(name) => void rename(name)} onCancel={() => stopEditing('title', topic.id)} />
      ) : (
        <h1 data-walk={topic.id}>
          <Words text={topic.name} />
        </h1>
      )}
      <Aka aliases={topic.aliases} />
      <p className="tp-gist">
        <Words text={topic.line ? withDates(topic.line, now) : topic.written ? '' : '这个主题还没有整理成正文，先列出相关的说法和收藏。'} />
      </p>
      {topic.shots.length > 0 && <Shots shots={topic.shots} sources={topic.sources} onOpen={props.onOpenOriginal} />}
      {note?.part === null && note.card}
      {!fresh && <Under topic={topic} now={now} onHead={props.onHead} onOpenTopic={props.onOpenTopic} />}
      {!folds && <>{twig}{below}{wrong}</>}
      {props.trouble}
      {folds && (
        <>
          {judged.map(written)}
          {wrong}
          {topic.gaps.length > 0 && (
            <section className="tp-sec">
              <h3 className="tp-label" data-head="gaps">{HEADS.gaps}</h3>
              {gaps}
            </section>
          )}
          {twig}
          {below}
          <header className="tp-rest">
            <h3 className="tp-label">详细内容</h3>
            <button type="button" className="part-focus" onClick={folds.onAll}>
              {folds.all ? '全部收起' : '全部展开'}
            </button>
          </header>
        </>
      )}
      {plan.sections.filter((one) => !judged.includes(one)).map(written)}
      {plan.loose.length > 0 && headed('loose', HEADS.loose, `${plan.loose.length} 句`, <>
        <Listed claims={plan.loose} at="loose" {...{ redrawn }} {...picking} />
        {panel('loose')}
      </>)}
      {plan.unused.length > 0 && headed('unused', HEADS.unused, `${plan.unused.length} 句`, <>
        <Listed claims={plan.unused} at="unused" {...{ redrawn }} {...picking} />
        {panel('unused')}
      </>)}
      {!topic.written && topic.sources.length > 0 && headed('raw', HEADS.raw, `${topic.sources.length} 条`, (
        <ul className="tp-raw">
          {topic.sources.map((item) => (
            <li key={item.key}>
              <From item={item} now={now} onOpen={() => props.onOpenOriginal(item.key)} always />
              <p>{item.title}</p>
            </li>
          ))}
        </ul>
      ))}
      {ages && topic.timeline.length > 0 && headed('time', HEADS.time, withDates(topic.timeline[0]!.text, now), (
        <TimeLine moments={topic.timeline} ages={ages} picked={picked} has={(claim) => plan.byId.has(claim)} />
      ))}
      {/* 一步步看时，前几步没有，走到最后和别的几节一起出来 */}
      {(!fresh || topic.uses.length > 0) && <Uses topic={topic} run={run} onCopy={props.onCopy} onOpenEntry={props.onOpenEntry} onOpenUrl={onOpenUrl} />}
      {!folds && topic.gaps.length > 0 && headed('gaps', HEADS.gaps, '', gaps)}
      {topic.related.length > 0 && headed('related', HEADS.related, topic.related.map((one) => one.topic.name).join('、'), (
        <ul className="tp-related">
          {topic.related.map((one) => (
            <li key={one.topic.id}>
              <button type="button" className="part-focus" onClick={() => props.onOpenTopic(one.topic.id)}>
                <b>{one.topic.name}</b>
                <span><Spelled text={one.why} /></span>
              </button>
            </li>
          ))}
        </ul>
      ))}
      {topic.together.length > 0 && headed('together', HEADS.together, `${topic.together.length} 回`, (
        <Together turns={topic.together} now={now} run={run} onOpen={props.onOpenOriginal} />
      ))}
      {topic.history.length > 0 && headed('history', HEADS.history, `最近一次 ${dateText(new Date(topic.history[0]!.at), now)}`, (
        <History turns={topic.history} now={now} run={run} />
      ))}
    </article>
  );
}
