// 一份报告：题目、哪天写的用了几条，下面先答、再分开说。正在写的写好一块出一块，那时候的出处还没核对，只是一个小圆点，核对完才是能点的小数字。
// 右边放得下时，凭哪几条写的列在右边（外壳摆）；放不下时列在最后面。写好的能选中一段叫助手改：正在改的那几块变淡，改好换上（swap.ts）。
import { useMemo, useRef, useSyncExternalStore } from 'react';
import type { Report, ReportSource } from '../../bridge';
import { Failed } from '../../library';
import { Count, StatusDot, useKeptScroll, useStable } from '../../parts';
import { dateText } from '../../shared';
import { BlockView } from './BlockView';
import { PickAsk } from './PickAsk';
import { QuotePeek, usePeek } from './QuotePeek';
import { numbersOf, spotsOf } from './readReport';
import type { ReportFeed } from './reportFeed';
import { SourceList } from './SourceList';
import { held, hold } from './spot';
import { useSwap } from './swap';
import { useReport } from './useReport';
import '../../styles/reportPage.css';
import './report.css';

export interface ReportPageProps {
  feed: ReportFeed;
  /** 凭哪几条写的列在右边，这里就不再列 */
  beside: boolean;
  /** 右边开着哪条收藏 */
  opened: number | null;
  onOpen(source: ReportSource, quote?: string): void;
  /** 叫开底下的框，带上选中的字 */
  onAsk(): void;
}

export function ReportPage({ feed, onAsk, ...rest }: ReportPageProps) {
  const { report, state } = useReport(feed);
  if (report) return <Written {...{ report, onAsk, ...rest }} />;
  if (state.status === 'loading') return null;
  return <Failed title="无法打开这份报告" offline={state.status === 'offline'} message={state.message ?? ''} again={feed.again} />;
}

function Written({ report, beside, opened, onOpen, onAsk }: { report: Report } & Omit<ReportPageProps, 'feed'>) {
  const { blocks, sources, state } = report, writing = state === 'writing', now = useMemo(() => new Date(), [report]);
  const numberOf = useMemo(() => numbersOf(sources), [sources]), spots = useMemo(() => spotsOf(report), [report]);
  /** 每一块以前有几处 */
  const before = useMemo(() => {
    let sum = 0;
    return blocks.map((block) => {
      const from = sum;
      sum += spotsOf({ blocks: [block], sources }).length;
      return from;
    });
  }, [blocks, sources]);
  const spot = useSyncExternalStore(held.subscribe, held.get), body = useRef<HTMLDivElement>(null), lit = useRef<HTMLElement>(null);
  // 改过一段，后面的都挪了一位：不再是那一条的就不亮
  const on = spot?.report === report.id && spot.item === opened && spots[spot.at]?.source.item?.id === opened ? spot.at : null;
  useKeptScroll(body, `report/${report.id}`);
  useSwap(report, body, lit);
  const peek = usePeek(spots);
  const open = useStable((at: number) => {
    const { source, quote } = spots[at]!;
    if (source.gone) return;
    peek.hide();
    hold(source.item ? { report: report.id, at, item: source.item.id } : null);
    onOpen(source, quote);
  });
  const openPicture = useStable((source: ReportSource) => {
    hold(null);
    onOpen(source);
  });
  return (
    <article className="rp" data-writing={writing || undefined} {...peek.over}>
      <h1 data-report-head="" data-content="">{report.title}</h1>
      <Meta report={report} now={now} />
      <div className="rp-body" data-content="" ref={body}>
        {blocks.map((block, at) => (
          <div key={at} className="rp-block" data-passage={writing ? undefined : ''} data-changing={block.changing} aria-busy={block.changing}>
            <BlockView
              {...{ block, sources, numberOf, writing }}
              lead={at === 0}
              from={before[at]!}
              on={on !== null && on >= before[at]! && on < (before[at + 1] ?? spots.length) ? on : null}
              onCite={open}
              onOpen={openPicture}
            />
          </div>
        ))}
        {writing && !blocks.length && <div className="rp-wait" aria-hidden="true"><i /><i /><i /></div>}
      </div>
      {!beside && sources.length > 0 && (
        <section className="rp-from">
          <h2>来源<Count value={sources.length} /></h2>
          <SourceList {...{ report, now, onOpen }} />
        </section>
      )}
      <i className="rp-lit" ref={lit} aria-hidden="true" />
      {!writing && <PickAsk {...{ body, onAsk }} />}
      <QuotePeek {...peek} now={now} />
    </article>
  );
}

function Meta({ report: { state, checking, problem, beganAt, sources }, now }: { report: Report; now: Date }) {
  if (state === 'writing') {
    return <p className="rp-meta" role="status"><StatusDot state="running" />{checking ? '正在核对原话' : '正在撰写'}</p>;
  }
  const used = sources.length > 0 && `用了 ${sources.length} 条`, date = dateText(beganAt, now);
  if (state === 'failed') return <p className="rp-meta" data-bad="">{[date, used, `未写完：${problem ?? '模型没有回应'}`].filter(Boolean).join(' · ')}</p>;
  const pages = sources.filter((one) => one.kind === 'web').length, from = pages ? `其中 ${pages} 条来自网页` : '只在你的收藏里查找，没有上网';
  return <p className="rp-meta">{[date, used, state === 'stopped' ? '写到一半停下了' : from].filter(Boolean).join(' · ')}</p>;
}
