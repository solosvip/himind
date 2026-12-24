// 一个拆解方向的列表页：按这个方向主要拿来做什么排（复制：一面墙；读、挑、打开、查各排各的）。
// 数据一截截要（看到快到头了再要），没到、没要到、还空着各写一句；底下是向知识库提问的那一条。
import { useCallback, useEffect, type ReactNode } from 'react';
import type { Direction, WindowShell } from '../../bridge';
import { useDirections, useEntryList, type Listing, type Pages } from '../../knowledge';
import { AskBox, useSize } from '../../knowledge-tree';
import { kbPage, navGo } from '../../nav';
import { Button, EmptyState } from '../../parts';
import { PromptWall } from './PromptWall';
import './library.css';

const ASK = { half: 170, height: 44, fromBottom: 66 };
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

/** 这一页的滚动区，底下浮着提问框 */
export function Sheet({ children, hint }: { children: ReactNode; hint: string }) {
  const [ref, size] = useSize();
  return (
    <div className="kb-lib" ref={ref}>
      <div className="kb-lib-scroll">{children}</div>
      {size && <AskBox cx={size.width / 2} stone={{ half: ASK.half, height: ASK.height, top: size.height - ASK.fromBottom }} hint={hint} />}
    </div>
  );
}

function Entries({ shell, direction }: { shell: WindowShell; direction: Direction }) {
  const grouped = direction.use === 'copy' || direction.use === 'read' || direction.use === 'open';
  const { list, pages } = useEntryList(shell, direction.id, grouped);
  if (list.phase === 'loading') return null;
  if (list.phase === 'failed') return <Failed offline={list.offline} message={list.message} again={pages.again} />;
  if (!list.value.total) {
    return <EmptyState icon="book" title={`还没有${direction.name}`} note={`在任意一条收藏下方点「进知识库」，勾选「${direction.name}」后，拆解出的内容会列在这里。`} />;
  }
  return <Body shell={shell} direction={direction} listing={list.value} pages={pages} />;
}

function Body({ shell, direction, listing, pages }: { shell: WindowShell; direction: Direction; listing: Listing; pages: Pages }) {
  const loaded = listing.sections.reduce((sum, section) => sum + section.rows.length, 0);
  const onView = useCallback((index: number) => void (index > loaded - AHEAD && pages.more()), [loaded, pages]);
  // 要来的这些摆不满一屏时不会有「看到哪了」可报：先多要一截
  useEffect(() => void (loaded < AHEAD && pages.more()), [loaded, pages]);
  if (direction.use !== 'copy') return null;
  return (
    <Sheet hint="向知识库提问">
      <PromptWall shell={shell} listing={listing} onOpen={open} onView={onView} />
    </Sheet>
  );
}

export function LibraryPage({ shell, id }: { shell: WindowShell; id: string }) {
  const { directions, again } = useDirections(shell);
  if (!directions || directions.phase === 'loading') return null;
  if (directions.phase === 'failed') return <Failed offline={directions.offline} message={directions.message} again={again} />;
  const direction = directions.value.directions.find((one) => one.id === id);
  if (!direction) return <EmptyState icon="book" title="这个拆解方向已被删除" />;
  return <Entries key={id} shell={shell} direction={direction} />;
}
