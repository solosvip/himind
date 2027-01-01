// 底下的框接到窗口上（助手第 04、05 张）：停在哪一栏底下（右边开着详情时是左边那一栏，详情盖上来、铺满时是整个窗口），
// 挑了一行、去看全部交给谁做。收藏到搜到的那一页里打开（记一步，「‹」退回来），主题、条目、提示词到它自己那一页。
// 跟助手说话时带上窗口里正开着什么、主题页上点着哪一句；它指着的点了去哪看在 openRef.ts，它带他去哪一页在 openGoing.ts，刚改过的知识库的一处去那一页看（edits 的 walkTo）。
import { useEffect, useMemo, useSyncExternalStore } from 'react';
import { AskBar, foldOpen, type BarGo } from '../../assistant';
import type { AssistantPlace, AssistantRef } from '../../bridge';
import { leaveWalked, useCheck, useNotes, useWalked, walkTo } from '../../edits';
import { goFind } from '../../knowledge-find';
import {
  editOf, inCheck, inPrompts, inUnsorted, kbPage, navBack, navGo, navReturn, pageKey, promptsPage, reportOf, searchPage, topicAt, type NavState,
} from '../../nav';
import { tokenPx } from '../../parts';
import { promptView } from '../../prompts';
import { resultSource, writeQuery, type Conditions, type PickData, type PickNames } from '../../search';
import { pickFeatureModel } from '../../settings';
import { openTopic, usePicked } from '../../topic-page';
import { openFound } from './KnowledgePages';
import { stageWidth, type Layout } from './layout';
import { openGoing, type GoingTo } from './openGoing';
import { openRef } from './openRef';
import { layoutSizes } from './useWindow';

export interface AskLayerProps extends GoingTo {
  search: { data: PickData; names: PickNames };
  fallbackSource: string;
  layout: Layout;
  /** 窗口多宽 */
  width: number;
  /** 哪一页、开着哪条；这一页窗口上写的名字；列表里选中的几条 */
  nav: Pick<NavState, 'page' | 'detail'>;
  title: string;
  picked: readonly number[];
}

export function AskLayer({ shell, search: { data, names }, fallbackSource, layout, width, nav, title, picked, reach, openTab, narrow }: AskLayerProps) {
  const { page, detail } = nav;
  const whole = layout.mode === 'overlay' || layout.mode === 'full', stage = whole ? width : stageWidth(width, layoutSizes(), layout.sidebar === 'open');

  // 详情盖满窗口的时候打开了一条：展开着的收起来，不然正好挡着它
  useEffect(() => void (whole && detail !== null && foldOpen()), [whole, detail]);

  /** 搜到的那一页：开着语义搜索的照意思排 */
  const found = (query: Conditions) => {
    const how = data.semantic && query.q ? { what: query.what ?? '文字' } : { what: null, comments: false };
    return searchPage(resultSource(query, data, fallbackSource), writeQuery({ ...query, ...how }));
  };
  const view = promptView(shell), openPrompt = useSyncExternalStore(view.subscribe, () => view.get().open);
  const prompt = inPrompts(page) ? openPrompt : null, [kind, id] = page.path, spot = `${pageKey(page)}|${detail ?? ''}|${prompt ?? ''}`;
  const topic = topicAt(page.path) ?? (kind === 'entry' ? id : undefined), several = picked.length > 1;
  const sheet = useCheck(shell, inCheck(page)), edit = inCheck(page) ? (sheet?.batch ?? null) : editOf(page);
  const report = reportOf(page), onTopic = kind === 'topic' ? id : undefined, picks = usePicked(onTopic);
  // 走来看的那一处改动也能标注：写在主题页上的，说话时一起交过去
  const walked = useWalked(), walk = walked?.topic === onTopic ? walked : null, notes = useNotes(edit ?? walk?.batch ?? null);
  useEffect(() => leaveWalked(onTopic), [page]);
  const showing: AssistantPlace = {
    page: title,
    ...(detail !== null && !several && { item: detail }),
    ...(topic !== undefined && { topic }),
    // 点着一整条结论的，它不是哪一句说法：把那一条的字交过去
    ...(picks && (picks.said ? { quote: picks.said } : { claim: picks.claim })),
    ...(prompt !== null && { prompt }),
    ...(report !== null && { report }),
    ...(edit !== null && { edit }),
    ...(several && { picked: [...picked] }),
  };
  /** 正开着的就是助手指着的这一样；停在哪没变，就一直是同一个函数（说过的话不跟着重画） */
  const here = useMemo(
    () => (ref: AssistantRef) =>
      ref.kind === 'item' ? ref.id === detail
        : ref.kind === 'prompt' ? ref.id === prompt
          : ref.kind === 'report' ? ref.id === report
            : ref.kind === 'edit' ? ref.id === (edit ?? walk?.batch) : ref.kind !== 'web' && ref.key === topic && page.path.length <= 2,
    [spot, walk?.batch],
  );

  const go = (to: BarGo) => {
    if (to.to !== 'row') {
      if (to.to === 'list') return navGo(found(to.query));
      if (to.to === 'library') return goFind(to.query.q);
      view.clear();
      view.go(to.found!.prompts[0]!.kind);
      view.narrow({ q: to.query.q });
      return navGo(promptsPage());
    }
    const { row } = to;
    if (row.kind === 'topic') return openTopic(row.topic.id);
    if (row.kind === 'claim') return openTopic(row.claim.topic.id, row.claim.id);
    if (row.kind === 'entry') return openFound(row.entry);
    if (row.kind === 'prompt') {
      view.show(row.prompt.kind, row.prompt.id);
      return navGo(promptsPage());
    }
    const results = found(to.query);
    reach(pageKey(results), row.item.id);
    navGo(results);
  };
  /** 整理出来的新页撤掉了、他还停在那一页：回到来的地方；补进旧页的那一页还在，不动 */
  const undone = async (pages: readonly AssistantRef[]) => {
    if (!topic || !pages.some((one) => one.key === topic)) return;
    const left = await shell.knowledge.topic(topic);
    if (left.ok || left.reason === 'offline') return;
    // 正从那一页看着哪条的原文：那一页也跳过
    if (page.path[0] !== 'topic') navReturn(kbPage(['topic', topic]));
    navBack();
  };
  return (
    <AskBar
      {...{ shell, data, names, fallbackSource, showing, notes, spot, here }}
      where={inUnsorted(page) ? 'unsorted' : inCheck(page) && sheet?.left ? 'check' : null}
      lane={{ left: width - stage, width: whole ? width : (layout.list ?? stage) }}
      window={{ width, height: window.innerHeight }}
      lift={whole ? tokenPx('--h-foot') : 0}
      away={layout.mode === 'photo'}
      onGo={go}
      onUndone={(pages) => void undone(pages)}
      onOpen={(ref, quote) => (ref.at ? walkTo({ ...ref.at, batch: ref.id!, row: null }, onTopic) : openRef(shell, reach, ref, quote))}
      onGoing={(going) => openGoing({ shell, reach, openTab, narrow }, going)}
      onChoose={(at, again) => void pickFeatureModel({ shell, feature: 'assistant', at, openTab, title: '选择助手使用的模型', onPicked: again })}
    />
  );
}
