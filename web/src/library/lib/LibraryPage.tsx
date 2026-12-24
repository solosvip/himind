// 一个拆解方向的列表页：按这个方向主要拿来做什么排（查：连线；复制：一面墙；读、挑、打开各排各的）。
// 数据一截截要（看到快到头了再要），没到、没要到、还空着各写一句；底下是向知识库提问的那一条。
import { useCallback, useEffect, useMemo } from 'react';
import type { Direction, WindowShell } from '../../bridge';
import { useDirections, useEntryList, type Listing, type Pages } from '../../knowledge';
import { kbPage, navGo } from '../../nav';
import { Button, EmptyState } from '../../parts';
import { STARRED, useFilter, type Filter } from './filter';
import { PickList } from './PickList';
import { PromptWall } from './PromptWall';
import { ReadList } from './ReadList';
import { Sheet } from './Sheet';
import { sift, sifting } from './sift';
import { ToolRack } from './ToolRack';
import { Weave } from './Weave';
import './library.css';

/** 看到离要来的末尾还剩这么多张就接着要 */
const AHEAD = 60;

function Failed({ offline, message, again }: { offline: boolean; message: string; again(): void }) {
  return (
    <EmptyState icon="alert" title={offline ? '无法连接后台' : '无法读取知识库'} note={message}>
      <Button size="sm" onClick={again}>
        重试
      </Button>
    </EmptyState>
  );
}

const open = (id: string) => navGo(kbPage(['entry', id]));

function Entries({ shell, direction }: { shell: WindowShell; direction: Direction }) {
  const grouped = direction.use === 'copy' || direction.use === 'read' || direction.use === 'open';
  const { list, pages } = useEntryList(shell, direction.id, grouped);
  if (list.phase === 'loading') return null;
  if (list.phase === 'failed') return <Failed offline={list.offline} message={list.message} again={pages.again} />;
  if (!list.value.total) {
    return <EmptyState icon="book" title={`还没有${direction.name}`} note={`在任意一条收藏下方点「存到知识库」，勾选「${direction.name}」后，拆解出的内容会列在这里。`} />;
  }
  return <Body shell={shell} direction={direction} listing={list.value} pages={pages} />;
}

function Body({ shell, direction, listing, pages }: { shell: WindowShell; direction: Direction; listing: Listing; pages: Pages }) {
  const filter = useFilter(direction.id);
  const looking = sifting(filter);
  // 挑着看、找字的时候，没要来的查不到：把这一个方向全要来
  useEffect(() => void (looking && pages.all()), [looking, pages]);
  const loaded = listing.sections.reduce((sum, section) => sum + section.rows.length, 0);
  const onView = useCallback((index: number) => void (index > loaded - AHEAD && pages.more()), [loaded, pages]);
  // 要来的这些摆不满一屏时不会有「看到哪了」可报：先多要一截
  useEffect(() => void (loaded < AHEAD && pages.more()), [loaded, pages]);
  const all = useMemo(() => listing.sections.flatMap((section) => section.rows), [listing]);
  const rows = useMemo(() => sift(all, direction.use, filter), [all, direction.use, filter]);
  return (
    <Sheet hint="在知识库中搜索">
      {looking && !rows.length ? (
        listing.complete && <p className="kb-none">{nothing(filter)}</p>
      ) : direction.use === 'copy' ? (
        <PromptWall shell={shell} listing={listing} onOpen={open} onView={onView} />
      ) : direction.use === 'pick' ? (
        <PickList shell={shell} listing={listing} rows={rows} onOpen={open} onView={onView} />
      ) : direction.use === 'open' ? (
        <ToolRack shell={shell} listing={listing} onOpen={open} onView={onView} />
      ) : direction.use === 'look' ? (
        <Weave listing={listing} rows={rows} q={filter.q.trim()} onOpen={open} onView={onView} />
      ) : (
        <ReadList listing={listing} onOpen={open} onView={onView} />
      )}
    </Sheet>
  );
}

/** 挑完、找完什么都不剩时那一句 */
function nothing({ only, q }: Filter): string {
  if (q.trim()) return `没有找到「${q.trim()}」`;
  return only === STARRED ? '还没有标星的选题' : `没有${only}类的说法`;
}

export function LibraryPage({ shell, id }: { shell: WindowShell; id: string }) {
  const { directions, again } = useDirections(shell);
  if (!directions || directions.phase === 'loading') return null;
  if (directions.phase === 'failed') return <Failed offline={directions.offline} message={directions.message} again={again} />;
  const direction = directions.value.directions.find((one) => one.id === id);
  if (!direction) return <EmptyState icon="book" title="这个拆解方向已被删除" />;
  return <Entries key={id} shell={shell} direction={direction} />;
}
