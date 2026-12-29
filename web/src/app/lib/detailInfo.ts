// 详情最底下我记的那一条要的东西（item-info 模块的 InfoBar）：在哪几个分类、点了去哪、放进移出、为什么收、知识库、复制路径、在访达中显示。
// 所有来源照这一份画（2026-12-10 用户定都一样），DetailPane 拼好。
import type { Grown, Item, Reasons } from '../../bridge';
import { shownCategories, type Categories } from '../../categories';
import type { InfoBarProps } from '../../item-info';
import { gotText } from '../../knowledge';
import { shownReasons } from '../../reasons';
import type { Filing } from './useFiling';

export interface DetailInfoActions {
  /** 各套的全部分类（照侧栏的顺序；还没要到是 null） */
  categories: Pick<Categories, 'all'>;
  /** 这一条在知识库里拆出了什么；还没问到的没有 */
  grown: Grown | undefined;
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
  /** 拆过的：看拆出了什么，贴着那颗按钮开 */
  onGrown(item: Item, button: HTMLElement): void;
  /** 看它的原文哪句能信；topic 是它写进去最多的那个主题，没长到树上的没有 */
  onVerdict(item: Item, topic: string | undefined): void;
}

/** 写进哪个主题的话最多；一样多的算先写进去的那个 */
const mostIn = (topics: Grown['topics']) => [...topics].sort((a, b) => b.claims - a.claims)[0]?.id;

export function detailInfo(shown: Item, actions: DetailInfoActions): InfoBarProps {
  const { filing, grown } = actions;
  const got = grown ? gotText(grown.says.length, grown.entries.filter((one) => !one.direction.onTree).length) : '';
  const list = actions.categories.all ?? [];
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
    verdict: grown?.verdict ? { text: grown.verdict, open: () => actions.onVerdict(shown, mostIn(grown.topics)) } : null,
    kb: { got, open: (button) => (got ? actions.onGrown(shown, button) : actions.onKb(shown)) },
  };
}
