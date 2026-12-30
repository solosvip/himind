// 一个主题那一页：左边是它从哪几条收藏来、页上有哪几节，中间是正文，点哪句，旁边摆出哪句的依据。
// 窗口宽三栏（很宽、平常、挤一挤三档尺寸）；窄一档来源挪到题目下面、不摆目录；再窄依据也放到段落下面。
// 两条以上收藏长出来的，底下能按存入顺序一步步看（steps/）：正文只留到那一步为止说过的话，旁边换成这一步带来了什么。
// 助手刚改过一处、走来看它的（edited/）：滑到它眼前、点中它，旧的划掉、新的挨着写，旁边先只放一张小卡；再点一下那句话，平常的依据照样列在小卡下面。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties } from 'react';
import { useBarSeat } from '../../assistant';
import type { Claim, SourceItem, Topic, WindowShell } from '../../bridge';
import { navBeforeChange } from '../../nav';
import { showToast } from '../../parts';
import { EMPTY_SCENE, type Scene } from '../../strands';
import { showWalkPage } from '../../walk';
import { aimDone, aimOf, restAt, restFor } from './aim';
import { Article } from './Article';
import { ClaimTools } from './ClaimTools';
import { growVine, measureVine, paintVine, placeProof, type Drawn, type Lit, type Thread } from './drawPage';
import { keepPick, pickedIn } from './edited/picked';
import { placeEdited, type Edited } from './edited/placeEdited';
import { nearbyOf } from './nearby';
import { outlineOf } from './outline';
import { basisOf, heldIn, planTopic, sectionOf, wordsOf, type Chosen } from './plan';
import { Proof } from './Proof';
import { agesOf } from './rows/ages';
import { Also } from './rows/Also';
import { withDates } from './prose';
import { sitesOf } from './sites';
import { slideTo } from './slide';
import { Sources } from './Sources';
import { Dock } from './steps/Dock';
import { glide, holdStill, placesOf, type Place } from './steps/glide';
import { flash, landingOf, landOn, type Landing } from './steps/spots';
import { StepPanel } from './steps/StepPanel';
import { useSteps } from './steps/useSteps';
import { slideToHead, Toc } from './Toc';
import { Trouble } from './Trouble';
import { useChange } from './useChange';
import { useColumns } from './useColumns';
import { useFolds } from './fold/useFolds';
import { Basis, ToBasis } from './verdict/Basis';
import { bylinesOf } from './verdict/bylines';
import './topicPage.css';
import './topicBlocks.css';
import './topicEdit.css';

/** 页上不到这么几节的不摆目录 */
const HEADS = 3;
/** 每一页滚到哪了：回到这一页时还在原处 */
const scrolled = new Map<string, number>();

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
  /** 助手刚改过、走来看的那一处 */
  edited?: Edited | null;
  onOpenTopic(id: string): void;
  /** quote：到了那条收藏，标哪一句 */
  onOpenItem(item: SourceItem, quote?: string): void;
  /** 看这条收藏的原文：哪句能信；claim 是点中哪一句 */
  onOpenOriginal(key: string, claim?: string): void;
  /** 去知识库里那一份 */
  onOpenEntry(id: string): void;
  onOpenUrl(url: string): void;
}

export function TopicView({ shell, topic, now, edited = null, onOpenTopic, onOpenItem, onOpenOriginal, onOpenEntry, onOpenUrl }: TopicViewProps) {
  const run = useChange(shell);
  const { ref, size, columns, fit } = useColumns();
  const ready = size !== null && size.width > 0;
  const today = useMemo(() => new Date(now), [now]);
  // 从哪一句走来的，先点中它
  const [aim] = useState(() => aimOf(topic.id, planTopic(topic)));

  const scroller = useRef<HTMLDivElement>(null);
  const page = useRef<HTMLDivElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const proof = useRef<HTMLElement>(null);
  const drawn = useRef<Drawn | null>(null);
  /** 换一步以前各样东西在窗口哪、线是哪一幕：换完从那儿挪过去。held：滚到哪已经定好了 */
  const before = useRef<{ places: readonly Place[]; scene: Scene | undefined; held: boolean } | null>(null);
  /** 分步时点了一句，正要回到整页的那一处 */
  const landing = useRef<Landing | null>(null);
  const stepping = useSteps(topic, {
    whole: aim !== null,
    onMove: (rewind) => {
      if (rewind) scroller.current!.scrollTo({ top: 0, behavior: 'instant' });
      before.current = { places: placesOf(page.current!), scene: drawn.current?.scene, held: rewind };
    },
  });
  const { at, view } = stepping, seen = view?.topic ?? topic;

  const base = useMemo(() => {
    const paragraphs = seen.paragraphs.map((one) => ({ ...one, text: withDates(one.text, today) }));
    const facets = seen.facets.map((one) => ({ ...one, line: one.line && withDates(one.line, today) }));
    return planTopic({ ...seen, paragraphs, facets }, { trim: view?.trim, now: today });
  }, [seen, today, view]);
  const placed = useMemo(() => (edited && !view ? placeEdited(base, edited, today) : null), [base, edited, view, today]), plan = placed?.plan ?? base;
  const heads = useMemo(() => outlineOf(seen, plan), [seen, plan]);
  /** 旁边只放小卡：刚走过来，还没点过哪一句 */
  const [alone, setAlone] = useState(false);
  const [asked, setAsked] = useState<Chosen | null>(() => (aim ? { claim: aim, spot: null } : pickedIn(topic.id)));
  const pick = (next: Chosen) => {
    const said = wordsOf(plan, next);
    keepPick(topic.id, { ...next, ...(said && { said }) });
    setAsked(next);
    setAlone(false);
  };
  // 选中的那句改没了、挪走了：回到默认那一句。一步步看时不点中哪一句
  const chosen = useMemo((): Chosen | null => {
    if (view) return null;
    if (asked && plan.byId.has(asked.claim)) return asked;
    // 依据要摊在正文里的窄窗口，几条结论先完整露着，点了哪条再摊开
    if (plan.verdict) return columns === 1 ? null : plan.verdict;
    // 行太多、各节都收着的一页，没点开前不替他选哪一句
    if (plan.folded) return null;
    return plan.first ? { claim: plan.first, spot: null } : null;
  }, [asked, plan, view, columns]);
  const current = chosen ? plan.byId.get(chosen.claim) : undefined;
  /** 点着一整条结论：它由哪几句得来 */
  const basis = useMemo(() => chosen && basisOf(plan, chosen), [plan, chosen]);
  const { folds, wrongs, reveal, unfold } = useFolds(topic.id, plan, heads, { off: view !== null, first: aim });
  const sources = useMemo(() => new Map(topic.sources.map((item) => [item.key, item])), [topic]);
  const sites = useMemo(() => sitesOf(seen.claims), [seen]);
  const by = useMemo(() => bylinesOf(plan, sources, today), [plan, sources, today]);
  /** 亮着的：点中那句的来源到它那一节；一步步看时是这一步的收藏（查证那步是翻过的网页）到它动到的几节 */
  const lit = useMemo((): Lit => {
    if (at === null || !view) {
      const facet = chosen && sectionOf(plan, chosen), held = basis ?? (current ? [current] : []);
      const from = held.flatMap((one) => [...one.supports.map((support) => support.item), ...sites.of(one)]);
      return { sources: new Set(from), facets: new Set(facet ? [facet] : []) };
    }
    const step = stepping.steps[at - 1], touched = plan.sections.filter((one) => heldIn(plan, one).some((claim) => view.fresh.has(claim.id)));
    return { sources: new Set(step ? [step.key] : sites.all.map((one) => one.key)), facets: new Set(touched.flatMap((one) => one.facet ?? [])) };
  }, [at, view, stepping.steps, plan, chosen, current, basis, sites]);

  /** 换好点着的那一句以后，要滑到它眼前 */
  const seek = useRef<Pick<Chosen, 'claim' | 'spot'> | null>(null);
  /** 换好以后，要滑到哪一节 */
  const seekHead = useRef<string | null>(null);
  const [thread, setThread] = useState<Thread | null>(null);
  const [askAt, setAskAt] = useState<number | null>(null);
  // 底下的框对着正文；有「按存入顺序看」那一条时，停在哪由那一条说（Dock）
  useBarSeat(askAt === null || stepping.steps.length ? null : { x: askAt });

  useEffect(() => {
    aimDone();
    if (aim) keepPick(topic.id, { claim: aim, spot: null });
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
    // 换了一步：正读着的停在原来那么高。点了一句回到整页的，停住的是那一句，点着的换成页上那一处，马上又排一遍，那时再画
    const was = before.current, back = landing.current;
    if (was && !was.held) {
      was.held = true;
      landing.current = null;
      if (!back) holdStill(scroller.current!, root, was.places);
      const spot = back && landOn(scroller.current!, back);
      if (spot) return pick({ claim: back.claim, spot, ...(back.whole && { whole: true }) });
    }
    const to = seek.current, rest = to && restFor(scroller.current!, to.claim, to.spot);
    seek.current = null;
    if (rest !== null) slideTo(scroller.current!, rest);
    if (seekHead.current) slideToHead(scroller.current!, seekHead.current);
    seekHead.current = null;
    const side = root.querySelector<HTMLElement>('.tp-src');
    let gone = () => {}, halt: (() => void) | null = null, drew = '', tall = side?.offsetHeight;
    const sized = () => `${root.offsetWidth} ${root.offsetHeight}`;
    /** 左边那束线：换页时从它走出去、走进来 */
    const vine = () => {
      halt?.();
      halt = null;
      drawn.current = columns === 3 ? measureVine(root, plan, sites, lit) : null;
      gone();
      gone = showWalkPage({ id: topic.id, root: ref.current!, origin: root, scene: drawn.current ? ownedBy(drawn.current.scene, topic.id) : EMPTY_SCENE });
    };
    const draw = () => {
      vine();
      const box = root.getBoundingClientRect(), art = root.querySelector('.tp-art')!.getBoundingClientRect();
      setAskAt(art.left + art.width / 2 - box.left);
      setThread(columns > 1 && proof.current && chosen ? placeProof(root, scroller.current!, proof.current, chosen) : null);
      drew = sized();
    };
    const still = () => void (drawn.current && canvas.current && paintVine(canvas.current, drawn.current));
    draw();
    before.current = null;
    if (was) {
      const settle = glide(root, was.places), grown = canvas.current && growVine(canvas.current, () => drawn.current, still, was.scene);
      halt = () => {
        settle();
        grown?.();
      };
    } else still();
    // 字体晚到、段落换行变了：再量一遍；左边收着的几处展开了，只有那束线跟着走。头一声说的是刚量过的大小，不理
    const watch = new ResizeObserver(() => {
      if (sized() !== drew) draw();
      else if (side?.offsetHeight !== tall) vine();
      else return;
      tall = side?.offsetHeight;
      still();
    });
    watch.observe(root);
    if (side) watch.observe(side);
    return () => {
      watch.disconnect();
      halt?.();
      gone();
    };
  }, [topic, plan, sites, lit, chosen, columns, size, folds]);

  /** 刚改好的正一样样出来 */
  const [arriving, setArriving] = useState(false);
  // 助手改好一处：回到整页、滑到它眼前、点中它。撤了、又标注了的不滑
  useLayoutEffect(() => {
    if (!edited?.key || !ready) return;
    if (!placed) return stepping.go(null);
    setArriving(true);
    const { chosen: to } = placed, box = scroller.current!, rest = to ? null : restAt(box, box.querySelector('.tp-note'));
    if (rest !== null) slideTo(box, rest);
    if (!to) return;
    reveal(to.claim, to.spot);
    seek.current = to;
    pick(to);
    setAlone(true);
  }, [ready, edited?.key, placed?.drawn]);

  /** 去页上那一句；一步步看时只滑过去、亮一下，还停在这一步 */
  const go = (claim: string) => {
    if (!view) {
      reveal(claim);
      seek.current = { claim, spot: null };
      return pick({ claim, spot: null });
    }
    const box = scroller.current!, rest = restFor(box, claim);
    if (rest !== null) slideTo(box, rest);
    flash(box.querySelector('.tp-art')!, claim);
  };
  /** 滑到时间线；它收着的先展开，展开了再滑 */
  const toTimeLine = () => {
    if (!folds || folds.opened.has('time')) return void slideToHead(scroller.current!, 'time');
    seekHead.current = 'time';
    unfold('time');
  };
  const ages = view ? null : agesOf(topic, sources, { now: today, onOpenOriginal, onGo: go });
  const list = <Sources of={topic.id} items={seen.sources} {...{ sites, onOpenOriginal, onOpenUrl }} lit={lit.sources} claim={current} now={today} />;
  const card = edited && placed && <div className="tp-note">{edited.card(placed.drawn)}</div>;
  /** 点着的就是刚改过的那一处：小卡跟着它 */
  const its = placed?.chosen, sameSpot = !chosen?.spot || !its?.spot || chosen.spot === its.spot;
  const onIt = its && chosen?.claim === its.claim && (edited!.claim !== null || sameSpot);
  const panel = (claim: Claim) => <>{onIt && card}{!(onIt && alone) && proven(claim)}</>;
  const proven = (claim: Claim) => {
    if (basis) return <Basis claims={basis} sources={sources} now={today} onOpen={(one) => pick({ claim: one, spot: chosen!.spot })} />;
    // 从一整条结论里点开的一句：上面留着回去的路
    const within = chosen !== null && basisOf(plan, { ...chosen, whole: true }) !== null;
    const head = (
      <>
        {within && <ToBasis onOpen={() => pick({ ...chosen, whole: true })} />}
        <ClaimTools claim={claim} page={topic.id} run={run} nearby={() => nearbyOf(shell, topic)} />
      </>
    );
    const more = ages && <Also claim={claim} ages={ages} inline={columns === 1 && claim.row && !within} onOpenTopic={onOpenTopic} />;
    return <Proof {...{ claim, sources, head, more, onOpenItem, onOpenEntry, onOpenOriginal, onOpenUrl }} spelled={within} now={today} />;
  };
  /** 点正文里的一句，看它的依据；一步步看时先回到整页，点的那一处不动 */
  const choose = (next: Chosen) => {
    if (view) {
      landing.current = landingOf(scroller.current!.querySelector('.tp-art')!, next);
      stepping.go(null);
      reveal(next.claim, next.spot);
    }
    pick(view ? { claim: next.claim, spot: null } : next);
  };
  const brought = view && <StepPanel step={stepping.steps[at! - 1]!} at={at!} {...{ view, plan, sites, onOpenOriginal }} now={today} onGo={go} />;
  const copy = (text: string, said = '已复制') => {
    shell.copyText(text);
    showToast(said, { icon: 'copy' });
  };

  return (
    <div className="tp" ref={ref} data-columns={columns} data-fit={fit} data-arriving={arriving || undefined}
      onAnimationEnd={({ animationName }) => void (animationName === 'tp-note-in' && setArriving(false))}>
      <div className="tp-scroll" ref={scroller}>
        {ready && (
          <div className="tp-in" ref={page}>
            {columns === 3 && <canvas className="tp-vine" ref={canvas} aria-hidden />}
            {columns === 3 && (
              <div className="tp-left">
                <aside className="tp-src">{list}</aside>
                {/* 各节收成一行一节时，页上那几行就是目录 */}
                {!folds && heads.length >= HEADS && <Toc heads={heads} lit={view && lit.facets} scroller={scroller} />}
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
              topic={seen}
              run={run}
              plan={plan}
              by={by}
              ages={ages}
              trouble={<Trouble shell={shell} topic={seen} />}
              now={today}
              chosen={chosen}
              fresh={view?.fresh ?? null}
              onPick={choose}
              onGo={go}
              onTimeLine={toTimeLine}
              folds={folds}
              note={card && !placed!.chosen ? { part: placed!.part, card } : null}
              wrongs={wrongs}
              inline={columns === 1 ? (claim) => <aside className="tp-proof">{panel(claim)}</aside> : null}
              below={
                columns < 3 && (
                  <>
                    {columns === 1 && brought && <aside className="tp-proof">{brought}</aside>}
                    <div className="tp-src-below">{list}</div>
                  </>
                )
              }
              onCopy={copy}
              onOpenTopic={onOpenTopic}
              onOpenOriginal={onOpenOriginal}
              onOpenEntry={onOpenEntry}
              onOpenUrl={onOpenUrl}
            />
            {columns > 1 && current && (
              <aside className="tp-proof" ref={proof} key={basis ? chosen!.spot : current.id}>
                {panel(current)}
              </aside>
            )}
            {columns > 1 && brought && <aside className="tp-proof tp-lane">{brought}</aside>}
          </div>
        )}
      </div>
      {stepping.steps.length > 0 && size && askAt !== null && <Dock stepping={stepping} now={today} size={size} middle={askAt} />}
    </div>
  );
}
