// 一个主题那一页：左边是它从哪几条收藏来、页上有哪几节，中间是正文，点哪句，旁边摆出哪句的依据。
// 窗口宽三栏（很宽、平常、挤一挤三档尺寸）；窄一档来源挪到题目下面、不摆目录；再窄依据也放到段落下面。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties } from 'react';
import type { Claim, SourceItem, Topic, WindowShell } from '../../bridge';
import { AskBox, useSize } from '../../knowledge-tree';
import { navBeforeChange } from '../../nav';
import { showToast } from '../../parts';
import { EMPTY_SCENE, type Scene } from '../../strands';
import { showWalkPage } from '../../walk';
import { aimDone, aimOf, restFor } from './aim';
import { Article } from './Article';
import { ClaimTools } from './ClaimTools';
import { drawVine, placeProof, type Thread } from './drawPage';
import { nearbyOf } from './nearby';
import { outlineOf } from './outline';
import { planTopic, type Chosen } from './plan';
import { Proof } from './Proof';
import { withDates } from './prose';
import { quoteIn } from './quoteIn';
import { sitesOf } from './sites';
import { slideTo } from './slide';
import { Sources } from './Sources';
import { Toc } from './Toc';
import { Trouble } from './Trouble';
import { useChange } from './useChange';
import './topicPage.css';
import './topicBlocks.css';
import './topicEdit.css';

/** 内容区多宽开几栏；三栏里很宽和挤一挤各换一套尺寸 */
const THREE = 880;
const TWO = 700;
const WIDE = 1400;
const TIGHT = 1140;
const ASK = { half: 170, height: 44, fromBottom: 66 };
/** 页上不到这么几节的不摆目录 */
const HEADS = 3;
/** 每一页滚到哪了：回到这一页时还在原处 */
const scrolled = new Map<string, number>();
/** 每个主题点着哪一处：走出去再回来，右边列的还是它的依据 */
const picks = new Map<string, Chosen>();

/** 这一束线、这几片叶子都归这个主题：换页时树上、名单里它那几根线才接得过来 */
const ownedBy = (scene: Scene, topic: string): Scene => ({
  ...scene,
  strands: scene.strands.map((one) => ({ ...one, kin: [...one.kin, topic] })),
  leaves: scene.leaves.map((one) => ({ ...one, under: [...one.under, topic] })),
});

interface TopicViewProps {
  shell: WindowShell;
  topic: Topic;
  now: string;
  onOpenTopic(id: string): void;
  /** quote：到了那条收藏，标哪一句 */
  onOpenItem(item: SourceItem, quote?: string): void;
  /** 去知识库里那一份 */
  onOpenEntry(id: string): void;
  onOpenUrl(url: string): void;
}

export function TopicView({ shell, topic, now, onOpenTopic, onOpenItem, onOpenEntry, onOpenUrl }: TopicViewProps) {
  const run = useChange(shell);
  const [ref, size] = useSize();
  const width = size?.width ?? 0;
  const columns = width >= THREE ? 3 : width >= TWO ? 2 : 1;
  const fit = columns < 3 ? undefined : width >= WIDE ? 'wide' : width < TIGHT ? 'tight' : undefined;
  const ready = width > 0;
  const today = useMemo(() => new Date(now), [now]);
  const shown = useMemo(() => topic.paragraphs.map((one) => ({ ...one, text: withDates(one.text, today) })), [topic, today]);
  const plan = useMemo(() => planTopic({ ...topic, paragraphs: shown }), [topic, shown]);
  const heads = useMemo(() => outlineOf(topic, plan), [topic, plan]);
  // 从哪一句走来的，先点中它
  const [aim] = useState(() => aimOf(topic.id, plan));
  const [asked, setAsked] = useState<Chosen | null>(() => (aim ? { claim: aim, spot: null } : (picks.get(topic.id) ?? null)));
  const pick = (next: Chosen) => {
    picks.set(topic.id, next);
    setAsked(next);
  };
  // 选中的那句改没了、挪走了：回到默认那一句
  const chosen = useMemo((): Chosen | null => {
    if (asked && plan.byId.has(asked.claim)) return asked;
    return plan.first ? { claim: plan.first, spot: null } : null;
  }, [asked, plan]);
  const current = chosen ? plan.byId.get(chosen.claim) : undefined;
  const sources = useMemo(() => new Map(topic.sources.map((item) => [item.key, item])), [topic]);
  const sites = useMemo(() => sitesOf(topic.claims), [topic]);

  const scroller = useRef<HTMLDivElement>(null);
  const page = useRef<HTMLDivElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const proof = useRef<HTMLElement>(null);
  /** 换好点着的那一句以后，要滑到它眼前 */
  const seek = useRef<string | null>(null);
  const [thread, setThread] = useState<Thread | null>(null);
  const [askAt, setAskAt] = useState<number | null>(null);

  useEffect(() => {
    aimDone();
    if (aim) picks.set(topic.id, { claim: aim, spot: null });
  }, [topic.id, aim]);

  // 正文排出来了才滚得过去：滚到走来的那一句，不是从哪一句来的滚回上次看到的地方；换页前一刻记下
  useLayoutEffect(() => {
    if (!ready) return;
    const box = scroller.current!;
    box.scrollTop = aim ? 0 : (scrolled.get(topic.id) ?? 0);
    const rest = aim ? restFor(box, aim) : null;
    if (rest !== null) box.scrollTop = rest;
    return navBeforeChange(() => scrolled.set(topic.id, box.scrollTop));
  }, [topic.id, ready, aim]);

  // 量页面、画左边那束线、摆右边的依据和牵过去的那根线（drawPage.ts）
  useLayoutEffect(() => {
    const root = page.current;
    if (!root || !size) return;
    const rest = seek.current ? restFor(scroller.current!, seek.current) : null;
    seek.current = null;
    if (rest !== null) slideTo(scroller.current!, rest);
    // 左边那束线：换页时从它走出去、走进来
    let bundle: Scene = EMPTY_SCENE;
    let gone = () => {};
    const draw = () => {
      const box = root.getBoundingClientRect(), art = root.querySelector('.tp-art')!.getBoundingClientRect();
      setAskAt(art.left + art.width / 2 - box.left);
      if (columns === 3 && canvas.current) bundle = ownedBy(drawVine(root, canvas.current, plan, sites, chosen), topic.id);
      setThread(columns > 1 && proof.current && chosen ? placeProof(root, scroller.current!, proof.current, chosen) : null);
      gone();
      gone = showWalkPage({ id: topic.id, root: ref.current!, origin: root, scene: bundle });
    };
    draw();
    // 字体晚到、段落换行变了：再量一遍
    const watch = new ResizeObserver(draw);
    watch.observe(root);
    return () => {
      watch.disconnect();
      gone();
    };
  }, [topic, plan, sites, chosen, columns, size]);

  // 来源那一行点进去：标选中那句在这条收藏里的原话
  const openSource = (item: SourceItem) => onOpenItem(item, quoteIn([current, ...topic.claims], item.key));
  const list = <Sources topic={topic} sites={sites} claim={current} now={today} onOpenItem={openSource} onOpenUrl={onOpenUrl} />;
  const panel = (claim: Claim) => {
    const head = <ClaimTools claim={claim} run={run} nearby={() => nearbyOf(shell, topic)} />;
    return <Proof claim={claim} sources={sources} now={today} head={head} onOpenItem={onOpenItem} onOpenEntry={onOpenEntry} onOpenUrl={onOpenUrl} />;
  };
  const go = (claim: string) => {
    seek.current = claim;
    pick({ claim, spot: null });
  };
  const copy = (text: string) => {
    shell.copyText(text);
    showToast('已复制', { icon: 'copy' });
  };

  return (
    <div className="tp" ref={ref} data-columns={columns} data-fit={fit}>
      <div className="tp-scroll" ref={scroller}>
        {ready && (
          <div className="tp-in" ref={page}>
            {columns === 3 && <canvas className="tp-vine" ref={canvas} aria-hidden />}
            {columns === 3 && (
              <div className="tp-left">
                <aside className="tp-src">{list}</aside>
                {heads.length >= HEADS && <Toc heads={heads} scroller={scroller} />}
              </div>
            )}
            {/* 写在正文前面：段落右边那颗「更多」盖在线上 */}
            {thread && columns > 1 && (
              <svg className="tp-thread" style={{ height: thread.height } as CSSProperties} aria-hidden="true">
                <path d={thread.d} />
                <circle cx={thread.x} cy={thread.y} r={2.4} />
              </svg>
            )}
            <Article
              topic={topic}
              run={run}
              plan={plan}
              trouble={<Trouble shell={shell} topic={topic} />}
              now={today}
              chosen={chosen}
              onPick={pick}
              onGo={go}
              inline={columns === 1 ? (claim) => <aside className="tp-proof">{panel(claim)}</aside> : null}
              below={columns < 3 && <div className="tp-src-below">{list}</div>}
              onCopy={copy}
              onOpenTopic={onOpenTopic}
              onOpenItem={openSource}
              onOpenEntry={onOpenEntry}
              onOpenUrl={onOpenUrl}
            />
            {columns > 1 && current && (
              <aside className="tp-proof" ref={proof} key={current.id}>
                {panel(current)}
              </aside>
            )}
          </div>
        )}
      </div>
      {size && askAt !== null && (
        <AskBox
          cx={Math.max(ASK.half + 12, Math.min(askAt, size.width - ASK.half - 12))}
          stone={{ half: ASK.half, height: ASK.height, top: size.height - ASK.fromBottom }}
          hint="在知识库中搜索"
        />
      )}
    </div>
  );
}
