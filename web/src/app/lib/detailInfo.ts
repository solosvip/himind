// 详情最底下我记的那一条要的东西（item-info 模块的 InfoBar）：在哪几个分类、点了去哪、放进移出、为什么收、知识库、复制路径、在访达中显示。
// 所有来源照这一份画（2026-12-10 用户定都一样），DetailPane 拼好。
import type { Item, Reasons } from '../../bridge';
import { shownCategories, type Categories } from '../../categories';
import type { InfoBarProps } from '../../item-info';
import { shownReasons } from '../../reasons';
import type { Filing } from './useFiling';

export interface DetailInfoActions {
  /** 侧栏的分类（照侧栏的顺序；还没要到是 null） */
  categories: Pick<Categories, 'list'>;
  /** 这一条在知识库里拆出了几份；还没问到是 0 */
  grown: number;
  /** 点了一个分类：去这一条自己那个来源的这个分类 */
  openCategory(id: number): void;
  filing: Pick<Filing, 'pick' | 'file' | 'confirm' | 'refuse' | 'why'>;
  /** 原因表；还没要到是 null */
  reasons: Reasons | null;
  onCopy(item: Item): void;
  /** 在访达中显示这一条的 内容.md（公众号这条线第 21 张） */
  onReveal(item: Item): void;
  /** 存到知识库 */
  onKb(item: Item): void;
}

export function detailInfo(shown: Item, actions: DetailInfoActions): InfoBarProps {
  const { filing } = actions;
  const list = actions.categories.list ?? [];
  return {
    categories: shownCategories(shown.categories, list),
    // 放进了哪一个就不再猜；一个一个找：要照把握大的在前，不照侧栏的顺序
    maybe: shown.categories.length ? [] : (shown.maybeCategories ?? []).flatMap((id) => shownCategories([id], list)),
    accept: (id) => void filing.file([shown], id, true),
    refuse: (one) => void filing.refuse(shown, one),
    openCategory: actions.openCategory,
    removeFrom: (id) => void filing.file([shown], id, false),
    byAI: shown.aiCategories ?? [],
    confirm: (id) => void filing.confirm(shown, id),
    addTo: (button) => filing.pick([shown], button),
    reasons: shownReasons(shown, actions.reasons?.reasons ?? []),
    addReason: (button) => filing.why.pick(shown, button),
    removeReason: (one) => void filing.why.remove(shown, one),
    copy: () => actions.onCopy(shown),
    reveal: () => actions.onReveal(shown),
    kb: { entries: actions.grown, open: () => actions.onKb(shown) },
  };
}
