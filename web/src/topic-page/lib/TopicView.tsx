// 一个主题那一页：左边是它从哪几条收藏来，中间是正文，点哪句，旁边摆出哪句的依据。
// 窗口宽三栏（很宽、平常、挤一挤三档尺寸）；窄一档来源挪到题目下面；再窄依据也放到段落下面。
import { Fragment, useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties } from 'react';
import type { Claim, SourceItem, Topic, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { AskBox, inks, useSize } from '../../knowledge-tree';
import { navBeforeChange } from '../../nav';
import { EMPTY_SCENE, fitCanvas, paint, type Scene } from '../../strands';
import { showWalkPage } from '../../walk';
import { aimDone, aimOf, showClaim } from './aim';
import { Article } from './Article';
import { ClaimTools } from './ClaimTools';
import { From } from './From';
import { nearbyOf } from './nearby';
import { planTopic } from './plan';
import { Proof } from './Proof';
import { quoteIn } from './quoteIn';
import { ROLE_WORDS, sitesOf, type Site } from './sites';
import { threadStart } from './thread';
import { Trouble } from './Trouble';
import { vineScene, type VineSource } from './vine';
import { useChange } from './useChange';
import './topicPage.css';
import './topicEdit.css';

/** 内容区多宽开几栏；三栏里很宽和挤一挤各换一套尺寸 */
const THREE = 880;
const TWO = 700;
const WIDE = 1400;
const TIGHT = 1140;
const ASK = { half: 170, height: 44, fromBottom: 66 };
/** 每一页滚到哪了：回到这一页时还在原处 */
const scrolled = new Map<string, number>();
/** 每个主题点着哪一句：走出去再回来，右边列的还是它的依据 */
const picks = new Map<string, string>();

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

/** 左边列查证翻过的几处：出处、第三方；以前查的没记是哪种，另放一组 */
const SITE_GROUPS = [
  ['origin', ROLE_WORDS.origin],
  ['third', ROLE_WORDS.third],
  [null, '查证来源'],
] as const;

export function TopicView({ shell, topic, now, onOpenTopic, onOpenItem, onOpenEntry, onOpenUrl }: TopicViewProps) {
  const run = useChange(shell);
  const [ref, size] = useSize();
  const width = size?.width ?? 0;
  const columns = width >= THREE ? 3 : width >= TWO ? 2 : 1;
  const fit = columns < 3 ? undefined : width >= WIDE ? 'wide' : width < TIGHT ? 'tight' : undefined;
  const ready = width > 0;
  const plan = useMemo(() => planTopic(topic), [topic]);
  // 从哪一句走来的，先点中它
  const [aim] = useState(() => aimOf(topic.id, plan));
  const [chosen, setChosen] = useState<string | null>(() => aim ?? picks.get(topic.id) ?? null);
  const pick = (claim: string) => {
    picks.set(topic.id, claim);
    setChosen(claim);
  };
  // 选中的那句改没了、挪走了：回到默认那一句
  const picked = chosen && plan.byId.has(chosen) ? chosen : plan.first;
  const today = useMemo(() => new Date(now), [now]);
  const sources = useMemo(() => new Map(topic.sources.map((item) => [item.key, item])), [topic]);
  const sites = useMemo(() => sitesOf(topic.claims), [topic]);

  const scroller = useRef<HTMLDivElement>(null);
  const page = useRef<HTMLDivElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const proof = useRef<HTMLElement>(null);
  const [thread, setThread] = useState<{ d: string; x: number; y: number; height: number } | null>(null);
  const [askAt, setAskAt] = useState<number | null>(null);

  useEffect(() => {
    aimDone();
    if (aim) picks.set(topic.id, aim);
  }, [topic.id, aim]);

  // 正文排出来了才滚得过去：滚到走来的那一句，不是从哪一句来的滚回上次看到的地方；换页前一刻记下
  useLayoutEffect(() => {
    if (!ready) return;
    const box = scroller.current!;
    box.scrollTop = aim ? 0 : (scrolled.get(topic.id) ?? 0);
    if (aim) showClaim(box, aim);
    return navBeforeChange(() => scrolled.set(topic.id, box.scrollTop));
  }, [topic.id, ready, aim]);

  // 量页面、画左边那束线、摆右边的依据和牵过去的那根线
  useLayoutEffect(() => {
    const root = page.current;
    if (!root || !size) return;
    // 左边那束线：换页时从它走出去、走进来。认上这个主题，树上、名单里它那几根线才接得过来
    let bundle: Scene = EMPTY_SCENE;
    let gone = () => {};
    const hand = () => {
      gone();
      gone = showWalkPage({ id: topic.id, root: ref.current!, origin: root, scene: bundle });
    };
    const draw = () => {
      const origin = root.getBoundingClientRect();
      const at = (element: Element) => {
        const rect = element.getBoundingClientRect();
        return { x: rect.left - origin.left, y: rect.top - origin.top, right: rect.right - origin.left, height: rect.height };
      };
      const art = root.querySelector('.tp-art')!;
      const artBox = at(art);
      setAskAt(artBox.x + (artBox.right - artBox.x) / 2);
      const claim = picked ? plan.byId.get(picked) : undefined;

      if (columns === 3 && canvas.current) {
        const facets = [...art.querySelectorAll('[data-facet]')].map((element) => {
          const id = element.getAttribute('data-facet')!;
          return { id, y: at(element).y + 18, claims: topic.claims.filter((one) => one.facet === id).length };
        });
        const rows: VineSource[] = [...root.querySelectorAll('.tp-src [data-src]')].map((element) => {
          const key = element.getAttribute('data-src')!;
          const rect = at(element);
          const site = element.hasAttribute('data-site');
          const talks = (one: Claim) => (site ? sites.of(one).includes(key) : one.supports.some((held) => held.item === key));
          return { key, x: rect.right, y: rect.y + rect.height / 2, site, facets: [...new Set(topic.claims.filter(talks).map((one) => one.facet))] };
        });
        const lit = new Set([...(claim?.supports.map((one) => one.item) ?? []), ...sites.of(claim)]);
        const colors = inks();
        const scene = vineScene(rows, facets, artBox.x, lit, claim?.facet ?? null, {
          line: colors.ink,
          lit: colors.silk[1],
          leaf: colors.leaf[1],
          leafLit: colors.leaf[3],
        });
        const left = Math.min(...rows.map((row) => row.x), artBox.x - 60);
        const ctx = fitCanvas(canvas.current, artBox.x - left, root.offsetHeight);
        canvas.current.style.left = `${left}px`;
        canvas.current.style.width = `${artBox.x - left}px`;
        canvas.current.style.height = `${root.offsetHeight}px`;
        ctx.translate(-left, 0);
        paint(ctx, scene);
        bundle = {
          ...scene,
          strands: scene.strands.map((one) => ({ ...one, kin: [...one.kin, topic.id] })),
          leaves: scene.leaves.map((one) => ({ ...one, under: [...one.under, topic.id] })),
        };
      }

      const panel = proof.current;
      const start = picked && columns > 1 ? threadStart(art, picked) : null;
      if (!panel || !start) return setThread(null);
      const y = start.y - origin.top;
      const view = scroller.current!;
      const lowest = view.scrollTop + view.clientHeight - 96 - panel.offsetHeight;
      const top = Math.max(view.scrollTop + 16, Math.min(y - 11, lowest));
      panel.style.top = `${top}px`;
      const from = start.x - origin.left, to = at(panel).x - 13, bend = Math.max(from + 10, artBox.right + 14);
      const end = top + 11;
      const d =
        Math.abs(end - y) < 2
          ? `M${from} ${y}L${to} ${y}`
          : `M${from} ${y}L${bend} ${y}C${bend + (to - bend) * 0.55} ${y} ${bend + (to - bend) * 0.45} ${end} ${to} ${end}`;
      setThread({ d, x: to + 1, y: end, height: root.offsetHeight });
    };
    draw();
    hand();
    // 字体晚到、段落换行变了：再量一遍
    const watch = new ResizeObserver(() => {
      draw();
      hand();
    });
    watch.observe(root);
    return () => {
      watch.disconnect();
      gone();
    };
  }, [topic, plan, sites, picked, columns, size]);

  // 选中那句牵到的几条收藏、查过的几处：左边跟着亮
  const said = picked ? plan.byId.get(picked) : undefined;
  const fromItems = new Set(said?.supports.map((one) => one.item));
  const fromSites = new Set(sites.of(said));
  // 一处翻过好几页的：开选中那句查的那一页
  const pageOf = (site: Site) => said?.checked.find((one) => site.urls.includes(one.url))?.url ?? site.urls[0]!;
  // 来源那一行点进去：标选中那句在这条收藏里的原话
  const openSource = (item: SourceItem) => onOpenItem(item, quoteIn([said, ...topic.claims], item.key));
  const list = (
    <>
      <h4>{`来自 ${topic.sources.length} 条收藏`}</h4>
      <ol>
        {topic.sources.map((item) => (
          <li key={item.key} data-src={item.key} data-on={fromItems.has(item.key) || undefined}>
            <From item={item} now={today} onOpen={openSource} />
          </li>
        ))}
      </ol>
      {SITE_GROUPS.map(([role, name]) => {
        const rows = sites.all.filter((site) => site.role === role);
        return (
          rows.length > 0 && (
            <Fragment key={name}>
              <h4>{`${name} ${rows.length} 处`}</h4>
              <ol>
                {rows.map((site) => (
                  <li key={site.key} data-src={site.key} data-site="" data-on={fromSites.has(site.key) || undefined}>
                    <button type="button" className="tp-from part-focus" title={pageOf(site)} onClick={() => onOpenUrl(pageOf(site))}>
                      <Icon name="globe" size="sm" />
                      <span>{site.name}</span>
                    </button>
                  </li>
                ))}
              </ol>
            </Fragment>
          )
        );
      })}
    </>
  );
  const panel = (claim: Claim) => {
    const head = <ClaimTools claim={claim} run={run} nearby={() => nearbyOf(shell, topic)} />;
    return <Proof claim={claim} sources={sources} now={today} head={head} onOpenItem={onOpenItem} onOpenEntry={onOpenEntry} onOpenUrl={onOpenUrl} />;
  };
  const current = picked ? plan.byId.get(picked) : undefined;

  return (
    <div className="tp" ref={ref} data-columns={columns} data-fit={fit}>
      <div className="tp-scroll" ref={scroller}>
        {ready && (
          <div className="tp-in" ref={page}>
            {columns === 3 && <canvas className="tp-vine" ref={canvas} aria-hidden />}
            {columns === 3 && <aside className="tp-src">{list}</aside>}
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
              picked={picked}
              onPick={pick}
              inline={columns === 1 ? (claim) => <aside className="tp-proof">{panel(claim)}</aside> : null}
              below={columns < 3 && <div className="tp-src-below">{list}</div>}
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
