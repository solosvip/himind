// 底下的框接到窗口上（助手第 04 张）：停在哪一栏底下（右边开着详情时是左边那一栏，详情盖上来、铺满时是整个窗口），
// 挑了一行、去看全部交给谁做。收藏到搜到的那一页里打开（记一步，「‹」退回来），主题、条目、提示词到它自己那一页。
import { AskBar, type BarGo } from '../../assistant';
import type { WindowShell } from '../../bridge';
import { goFind } from '../../knowledge-find';
import { navGo, pageKey, promptsPage, searchPage } from '../../nav';
import { tokenPx } from '../../parts';
import { promptView } from '../../prompts';
import { resultSource, writeQuery, type Conditions, type PickData, type PickNames } from '../../search';
import { openTopic } from '../../topic-page';
import { openFound } from './KnowledgePages';
import { stageWidth, type Layout } from './layout';
import { layoutSizes } from './useWindow';

export interface AskLayerProps {
  shell: WindowShell;
  search: { data: PickData; names: PickNames };
  fallbackSource: string;
  layout: Layout;
  /** 窗口多宽 */
  width: number;
  reach(page: string, id: number): void;
}

export function AskLayer({ shell, search: { data, names }, fallbackSource, layout, width, reach }: AskLayerProps) {
  const whole = layout.mode === 'overlay' || layout.mode === 'full', stage = whole ? width : stageWidth(width, layoutSizes(), layout.sidebar === 'open');

  /** 搜到的那一页：开着语义搜索的照意思排 */
  const found = (query: Conditions) => {
    const how = data.semantic && query.q ? { what: query.what ?? '文字' } : { what: null, comments: false };
    return searchPage(resultSource(query, data, fallbackSource), writeQuery({ ...query, ...how }));
  };
  const go = (to: BarGo) => {
    if (to.to !== 'row') {
      if (to.to === 'list') return navGo(found(to.query));
      if (to.to === 'library') return goFind(to.query.q);
      const view = promptView(shell);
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
      promptView(shell).show(row.prompt.kind, row.prompt.id);
      return navGo(promptsPage());
    }
    const page = found(to.query);
    reach(pageKey(page), row.item.id);
    navGo(page);
  };
  return (
    <AskBar
      {...{ shell, data, names, fallbackSource }}
      lane={{ left: width - stage, width: whole ? width : (layout.list ?? stage) }}
      window={{ width, height: window.innerHeight }}
      lift={whole ? tokenPx('--h-foot') : 0}
      away={layout.mode === 'photo'}
      onGo={go}
    />
  );
}
