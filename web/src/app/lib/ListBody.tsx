// 列表那一栏里正文画哪一种（从 App.tsx 拆出来）：GitHub 的「全部」、一个分类、尚未归类是它自己的首页（project-home，GitHub这条线第 11 张），
// 别的来源、GitHub 的废纸篓、作者页、搜索结果是一条条的列表（item-list）。选中、多选、菜单、标记两种都一样，由外壳给。
import type { Authors } from '../../authors';
import type { Item, WindowShell } from '../../bridge';
import { shownCategories, type Categories } from '../../categories';
import type { InboxHandle } from '../../inbox';
import { ItemList, type FeedState, type ItemsFeed, type RowActions } from '../../item-list';
import { categoryPage, navGo, sourcePage, unsortedPage } from '../../nav';
import { isHomeFeed, ProjectHome } from '../../project-home';
import { pickFeatureModel } from '../../settings';
import type { Source } from '../../sources';
import { listEmpty } from './ListEmpty';
import { listHeader } from './listHeader';
import type { ListPage } from './useListPage';
import type { useBrowse } from './useBrowse';
import type { usePicking } from './usePicking';

type Header = Parameters<typeof listHeader>[0];

export interface ListBodyProps {
  shell: WindowShell;
  feed: ItemsFeed;
  items: FeedState;
  source: Source;
  list: ListPage;
  categories: Categories;
  browse: ReturnType<typeof useBrowse>;
  picking: ReturnType<typeof usePicking>;
  actions: RowActions;
  showMenu(targets: readonly Item[], at: { x: number; y: number }, ring?: HTMLElement): void;
  /** 焦点在详情里 */
  quiet: boolean;
  marks: readonly string[] | undefined;
  category: Parameters<typeof listEmpty>[0]['category'];
  findNote: Header['findNote'];
  profile: Header['profile'];
  author: Header['author'];
  authors: Authors;
  found: Header['found'];
  semantic: boolean;
  inbox: InboxHandle;
  onEmpty(): void;
  onViewing(id: number): void;
  width: number;
  place: string;
  openTab(tab: string): void;
}

export function ListBody(props: ListBodyProps) {
  const { shell, feed, items, source, categories, browse, picking, actions, quiet, list, findNote } = props;
  const { search, trash, scope, filter } = list;
  const all = categories.all ?? [];
  const shared = {
    ref: browse.list,
    selectedId: browse.selectedId,
    picked: picking.pickedIds,
    quiet,
    onOpen: picking.click,
    actions,
    onMenu: (item: Item, at: { x: number; y: number }, ring: HTMLElement | undefined) => props.showMenu(picking.targets(item), at, ring),
    onViewing: props.onViewing,
    width: props.width,
    place: props.place,
  };
  const empty = listEmpty({
    ...{ search, looked: items.looked, trash, category: props.category },
    ...{ pathOf: categories.pathOf, find: findNote, source: source.id, word: source.word },
  });
  const header = listHeader({
    ...{ shell, search, trash, scope, filter, items, findNote, profile: props.profile },
    ...{ found: props.found, author: props.author, onPin: props.authors.pin, onEmpty: props.onEmpty },
  });
  if (isHomeFeed(feed)) {
    return (
      <ProjectHome
        {...shared}
        shell={shell}
        feed={feed}
        categories={categories.list ?? []}
        semantic={props.semantic}
        inbox={props.inbox}
        onSelect={(id) => {
          browse.select(id);
          browse.list.current?.reveal(id);
        }}
        onCategory={(kind) =>
          navGo(
            kind === null ? sourcePage({ source: source.id, path: [] }, source.id) : kind === 'none' ? unsortedPage(source.id) : categoryPage(source.id, kind),
            { root: true },
          )
        }
        onSettings={props.openTab}
        header={header}
        emptyCategory={empty}
        onStars={() => props.openTab('GitHub 星标')}
        onPickModel={(feature, at, onPicked) => void pickFeatureModel({ shell, feature, at, onPicked, openTab: props.openTab })}
      />
    );
  }
  return (
    <ItemList
      key={props.place}
      {...shared}
      state={items}
      source={source}
      categoriesOf={(ids) => shownCategories(ids, all)}
      filter={search ? undefined : filter}
      marks={props.marks}
      empty={empty}
      header={header}
    />
  );
}
