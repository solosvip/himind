// 列表那一栏工具栏右边那一组：挑了几条时对它们的操作；知识库的提问、主题页的星标和更多；提示词的标星、模型、搜索；报告的复制和更多、归过类的一批换着看哪一格；作者目录的排法；
// 列表的筛选、文件排法、图片大小、搜文字还是图片视频、在此页中搜索。
// 哪样都没有的时候回 false：那一组整个不出现。
import type { ReactNode } from 'react';
import { DirectorySortControl } from '../../authors';
import type { Item, WindowShell } from '../../bridge';
import { PhotoSizeControl } from '../../item-list';
import { CapButton, Capsule, Segmented } from '../../parts';
import { PromptTools } from '../../prompt-page';
import { MeaningTool, type MeaningToolProps } from '../../search';
import type { Source } from '../../sources';
import { FileSortControl } from './fileSort';
import { KbTools } from './KnowledgePages';
import { filterOptions, type FilterChoice } from './listFilters';
import { paperTools, type Paper } from './papers';
import { PickedTools, type PickedRun } from './Picked';

interface PaneToolsOptions {
  /** 这一页有列表 */
  listed: boolean;
  picked: readonly Item[];
  pickedRun: PickedRun;
  kb: false | { shell: WindowShell; path: readonly string[] };
  prompts: false | WindowShell;
  paper: null | { shell: WindowShell; paper: Paper };
  directory: boolean;
  /** 列表的筛选那几样：废纸篓里、一条都没收过时没有 */
  filtering: boolean;
  source: Source;
  unread: number | null;
  filter: FilterChoice | null | undefined;
  onFilter(choice: FilterChoice): void;
  searching: boolean;
  /** 搜到的那一页、开着语义搜索：换着搜文字、图片、视频 */
  meaning: false | MeaningToolProps;
  /** GitHub 首页：查找在页里那个大输入框，这里不再放一颗 */
  home: boolean;
  findKey: string | undefined;
  onFind(): void;
}

export function paneTools(o: PaneToolsOptions): ReactNode {
  if (o.listed && o.picked.length) return <PickedTools items={o.picked} run={o.pickedRun} />;
  if (o.kb) return <KbTools shell={o.kb.shell} path={o.kb.path} />;
  if (o.prompts) return <PromptTools shell={o.prompts} />;
  if (o.paper) return paperTools(o.paper.shell, o.paper.paper);
  if (o.directory) return <DirectorySortControl />;
  if (!o.listed || !o.filtering) return false;
  return (
    <>
      <Segmented options={filterOptions(o.unread)} value={o.filter ?? 'all'} onChange={o.onFilter} label={`筛选${o.source.word}`} />
      {o.source.look === 'file' && <FileSortControl />}
      <PhotoSizeControl />
      {o.meaning && <MeaningTool {...o.meaning} />}
      {!o.home && (
        <Capsule>
          <CapButton icon="search" label={o.searching ? '修改搜索条件' : '在此页中搜索'} shortcut={o.findKey} pressed={o.searching} onClick={o.onFind} />
        </Capsule>
      )}
    </>
  );
}
