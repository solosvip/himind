// 详情里我记的那几样要的东西（item-info 模块）：bar 是最底下那一条——在哪几个分类、点了去哪、放进移出、为什么收、复制路径、在访达中显示，知识库亮出来以后还有知识库；
// rows 是正文下面的几行（知识库亮出来以后的「处理」）。所有来源照这一份画（2026-12-10 用户定都一样），DetailPane 拼好，条自己画、行交给各自的详情。
import type { Item, Kb, Reasons } from '../../bridge';
import { shownCategories, type Categories } from '../../categories';
import type { InfoBarProps, ItemInfoProps } from '../../item-info';
import { entryById } from '../../kb';
import { shownReasons } from '../../reasons';
import type { Filing } from './useFiling';

export interface DetailInfoActions {
  /** 拖进来的原件丢了、坏了（开着的详情交来的备份信息说的）：「处理」那行不写存了几张原图 */
  originalLost: boolean;
  /** 侧栏的分类（照侧栏的顺序；还没要到是 null） */
  categories: Pick<Categories, 'list'>;
  /** 知识库（找进过的条目的标题）；还没读出来是 null */
  kb: Kb | null;
  /** 点了一个分类：去这一条自己那个来源的这个分类 */
  openCategory(id: number): void;
  filing: Pick<Filing, 'pick' | 'file' | 'confirm' | 'refuse' | 'why'>;
  /** 原因表；还没要到是 null */
  reasons: Reasons | null;
  onCopy(item: Item): void;
  /** 在访达中显示这一条的 内容.md（公众号这条线第 21 张） */
  onReveal(item: Item): void;
  /** 知识库藏着时不给：没有「知识库」「处理」两行 */
  onKb?(item: Item): void;
  onRetry(item: Item): void;
}

export function detailInfo(shown: Item, actions: DetailInfoActions): { bar: InfoBarProps; rows: ItemInfoProps } {
  const { onKb, filing } = actions;
  const list = actions.categories.list ?? [];
  return {
    bar: {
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
      kb: onKb && { title: shown.kb === undefined ? null : (entryById(actions.kb, shown.kb)?.title ?? '知识库条目'), open: () => onKb(shown) },
    },
    rows: { proc: onKb && { state: shown.proc ?? null, images: actions.originalLost ? 0 : shown.media.length, retry: () => actions.onRetry(shown) } },
  };
}
