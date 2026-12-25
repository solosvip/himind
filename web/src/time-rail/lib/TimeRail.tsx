// 列表那一栏上的时间轴和滚动时浮出的日期（DESIGN.md「十二」）：向后台要每段几条（loadSegments），记着眼前那条是什么时候存的
// （作者页是什么时候发的：列表按发布时间排，轴和浮出的日期跟着）。
// 一共几条变了（新收进来、删掉了）、过了零点，重新数；上回没数成（后台没开、出错），后台又在了也再数。列表告诉这里眼前那条（ref 上的 viewing）；跳到一段交给外面（onJump）。
import { useEffect, useImperativeHandle, useRef, useState, type Ref, type RefObject } from 'react';
import type { Binned, Filter, SearchFilter, Shell } from '../../bridge';
import { DateChip } from './DateChip';
import { loadSegments } from './loadSegments';
import { Rail, type Viewing } from './Rail';
import type { Segment } from './segments';
import './timeRail.css';

export interface TimeRailHandle {
  /** 眼前那条是什么时候存的；before 是它前面那条（更新的）：null 是它就是最新的，undefined 是不知道 */
  viewing(at: Date, before: Date | null | undefined): void;
}

export interface TimeRailProps {
  shell: Shell;
  source: string;
  /** 列表只列未读、标星的（第 12 张工单）：轴也只数这一类；换了筛选马上重数，数好之前留着上一份的轴（不闪一下，待定第 152 张） */
  filter?: Filter;
  /** 看一个分类（第 13 张工单）：轴只数这个分类里的；换了分类是换了一页，轴跟着页面重来 */
  /** 'none' 是尚未归类（待定第 31 张） */
  category?: number | 'none';
  /** 看一个作者（第 14 张工单）：轴只数他的，按发布时间分段 */
  author?: string;
  /** 废纸篓那一页（第 15 张工单）：轴只数废纸篓里的 */
  trash?: Binned;
  /** 搜索结果（第 18 张工单）：轴只数搜到的（按保存时间）；换了条件是换了一页 */
  search?: SearchFilter;
  /** 一共几条：变了重新数 */
  total: number;
  /** 列表的滚动区：滚轮在轴上也滚它，它滚动时浮出日期 */
  scroller: RefObject<HTMLElement | null>;
  /** 跳到这一段的开头：until 之前存的最新那条 */
  onJump(until: Date): void;
  /** 眼前那条的上沿离第一条的位置多远（0 是正好停在开头，负的是滚进了它中间；不知道是 null） */
  eyeOffset(): number | null;
  ref?: Ref<TimeRailHandle>;
}

/** 一共几条变了以后等多久再数（一下收进好几条时只数一回） */
const RECOUNT = 300;

export function TimeRail({ shell, source, filter, category, author, trash, search, total, scroller, onJump, eyeOffset, ref }: TimeRailProps) {
  const now = useToday();
  const [segments, setSegments] = useState<Segment[]>([]);
  const [viewing, setViewing] = useState<Viewing | null>(null);
  /** 数好过的是哪一份（来源、筛选……）：同一份再数（新收进来、删掉了）隔 RECOUNT 一起数，换了一份马上数 */
  const countedFor = useRef<string | null>(null);
  /** 上回没数成：后台又在了再数（一共几条没变时，光靠 total 不会再数） */
  const missed = useRef(false);
  const [retries, setRetries] = useState(0);
  useImperativeHandle(ref, () => ({ viewing: (at, before) => setViewing({ at, before }) }), []);

  useEffect(() => {
    // 一条都没有（列表还没要到、真的空着）：不用问
    if (total === 0) return setSegments([]);
    const scope = JSON.stringify({ source, filter, category, author, trash, search });
    let live = true;
    const timer = setTimeout(
      () =>
        void loadSegments(shell, source, new Date(), { filter, category, author, trash, search }).then((found) => {
          if (!live) return;
          // 没要到：留着上次的，不变空
          missed.current = !found;
          if (!found) return;
          countedFor.current = scope;
          setSegments(found);
        }),
      countedFor.current === scope ? RECOUNT : 0,
    );
    return () => {
      live = false;
      clearTimeout(timer);
    };
  }, [shell, source, filter, category, author, trash, search, total, now, retries]);

  useEffect(
    () =>
      shell.subscribe((event) => {
        if (event.type === 'agent' && event.online && missed.current) setRetries((n) => n + 1);
      }),
    [shell],
  );

  return (
    <>
      <DateChip at={viewing?.at ?? null} now={now} scroller={scroller} />
      <Rail segments={segments} viewing={viewing} now={now} scroller={scroller} onJump={onJump} eyeOffset={eyeOffset} />
    </>
  );
}

/** 今天：过了零点换一个（「今天」「昨天」、每天一段跟着挪） */
function useToday(): Date {
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const midnight = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1).getTime();
    const timer = setTimeout(() => setNow(new Date()), midnight - Date.now() + 1000);
    return () => clearTimeout(timer);
  }, [now]);
  return now;
}
