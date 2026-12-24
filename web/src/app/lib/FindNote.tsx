// 「要不要找一找」（快速决策和技能第 15 张）：新建分类、改了分类说明以后，在尚未归类里找可放进去的。
// 两处都有，看的是同一份状态（useFinds，一个窗口一份）：尚未归类最上面写全部的，一个分类那一页只写这一个分类的；
// 一处点了「查找」「不用」「停止」，另一处跟着变，不会再问第二遍（2026-12-15 用户定）。样子在 FindCard。
// 以前的收藏不会自己发出去（2026-12-14 用户定「每次问一句，我点了才找」）：先问一句，点了「查找」才开始（要查几条、发给谁不再写，2026-12-15 用户定）；
// 在找时写进度、能停；找到的点「查看」一条条看（点一条在尚未归类里打开它，别的来源的到那个来源的尚未归类；详情里「可能是」的 × 就是不放），
// 「全部放入」一下放进去，⌘Z 能撤。停下了的接着找；一条都没找到的不出现。
import type { ReactNode } from 'react';
import type { Category, Find, Item, WindowShell } from '../../bridge';
import { categoryIcon, type Categories } from '../../categories';
import { navGo, pageKey, unsortedPage, useNav } from '../../nav';
import { Button, openMenu } from '../../parts';
import { sourceById } from '../../sources';
import { FindCard, Name } from './FindCard';
import { waitingText } from './findWaiting';
import { useFinds } from './useFinds';
import type { Filing } from './useFiling';

/** 等着点的有好几个分类时，胶囊最多列几个 */
const MOST_NAMES = 3;

export interface FindNoteProps {
  shell: WindowShell;
  categories: Categories;
  filing: Filing;
  /** 到了那一页、数据到了就打开这一条（useBrowse 的 reach） */
  reach(page: string, id: number): void;
  /** 只写这一个分类的（一个分类那一页）；不给是尚未归类最上面，写全部的 */
  only?: number;
  /** 放在哪：list 是列表最上面，page 是一个分类空着时空状态那段话下面 */
  where: 'list' | 'page';
}

/** App 里用：要画的地方各叫一次——尚未归类最上面不给编号，一个分类那一页给这个分类的编号；空状态里的给 'page' */
export const findNotes =
  (shell: WindowShell, categories: Categories, filing: Filing, reach: FindNoteProps['reach']) =>
  (only?: number, where: FindNoteProps['where'] = 'list'): ReactNode => (
    <FindNote shell={shell} categories={categories} filing={filing} reach={reach} only={only} where={where} />
  );

export function FindNote({ shell, categories, filing, reach, only, where }: FindNoteProps) {
  const { finds, recipient, busy, start, stop, close } = useFinds(shell);
  // 没给快速决策选模型（recipient 是 null）时等着点的那块不出现：点了也找不了
  const here = pageKey(useNav().page);
  const named = (id: number) => categories.byId.get(id);
  const path = (one: Category) => categories.pathOf(one);
  // 留在尚未归类里打开（不跳到全部推文，那一行还看得见）；已经在这一页的直接选中
  const openItem = (item: Item) => {
    const page = unsortedPage(item.source);
    reach(pageKey(page), item.id);
    if (pageKey(page) !== here) navGo(page);
  };
  const putAll = (find: Find, category: Category) => void filing.file(find.found, category.id, true);
  const view = (find: Find, category: Category, button: HTMLElement) =>
    openMenu(button, [
      { kind: 'heading', label: `可放入「${path(category)}」的 ${find.found.length} 条` },
      ...find.found.map((item: Item) => {
        const source = sourceById(item.source);
        const label = item.lead.split('\n')[0]?.trim() || '（无文字）';
        return { label, icon: source?.icon, detail: item.authorName || source?.name, onSelect: () => openItem(item) };
      }),
      { kind: 'separator' },
      { label: `全部放入「${path(category)}」`, icon: categoryIcon(category), onSelect: () => putAll(find, category) },
    ]);

  // 只说正在看的来源用的那一套里的
  const listed = new Set(categories.list?.map((one) => one.id));
  const mine = finds.filter((one) => listed.has(one.category) && (only === undefined || one.category === only));
  const offered = mine.filter((one) => one.state === 'offered');
  const rest = mine.filter((one) => one.state !== 'offered');
  if (!rest.length && (!offered.length || recipient === null)) return null;
  const waiting = offered.map((one) => one.category);
  const chips = only === undefined ? offered.flatMap((one) => named(one.category) ?? []).map((category) => ({ category, path: path(category) })) : [];

  return (
    <div className="find-notes">
      {recipient !== null && offered.length > 0 && (
        <FindCard
          where={where}
          state="offered"
          title={`要不要在尚未归类中查找可放入${only === undefined ? '以下' : '此'}分类的内容？`}
          chips={chips.slice(0, MOST_NAMES)}
          more={Math.max(0, chips.length - MOST_NAMES)}
          actions={
            <>
              <Button size="sm" busy={busy === `close${waiting.join()}`} onClick={() => close(waiting)}>
                不用
              </Button>
              <Button size="sm" variant="primary" busy={busy === `start${waiting.join()}`} onClick={() => start(waiting)}>
                查找
              </Button>
            </>
          }
        />
      )}
      {rest.map((find) => {
        const category = named(find.category)!;
        const count = find.found.length;
        const finding = find.state === 'finding';
        const name = <Name>{path(category)}</Name>;
        const title = finding ? <>正在查找可放入{name}的内容</> : count ? <>找到 {count} 条可放入{name}的内容</> : <>已停止查找可放入{name}的内容</>;
        return (
          <FindCard
            key={find.category}
            where={where}
            state={finding ? 'finding' : find.state === 'done' ? 'done' : 'stopped'}
            title={title}
            progress={find.state === 'done' ? undefined : { asked: find.asked, total: find.total }}
            progressLabel={`查找可放入「${path(category)}」的内容`}
            note={finding && find.waiting ? waitingText(find.waiting, new Date()) : undefined}
            problem={find.problem && `出错：${find.problem}`}
            actions={
              finding ? (
                <Button size="sm" busy={busy === `stop${find.category}`} onClick={() => stop(find.category)}>
                  停止
                </Button>
              ) : (
                <>
                  <Button size="sm" busy={busy === `close${find.category}`} onClick={() => close([find.category])}>
                    关闭
                  </Button>
                  {find.state === 'stopped' && (
                    <Button
                      size="sm"
                      variant={count ? 'secondary' : 'primary'}
                      busy={busy === `start${find.category}`}
                      onClick={() => start([find.category])}
                    >
                      {find.problem ? '重试' : '继续'}
                    </Button>
                  )}
                  {count > 0 && (
                    <Button size="sm" aria-haspopup="menu" onClick={(event) => view(find, category, event.currentTarget)}>
                      查看
                    </Button>
                  )}
                  {count > 0 && (
                    <Button size="sm" variant="primary" onClick={() => putAll(find, category)}>
                      全部放入
                    </Button>
                  )}
                </>
              )
            }
          />
        );
      })}
    </div>
  );
}
