// 侧栏（DESIGN.md「布局」，docs/adr/0009：侧栏在网页里，浮在纸上）：一栏装下全部导航。
// 最上面一行让开红绿灯、右边是「隐藏侧栏」；下面是收藏的来源，一个一格、一排四个（SourceGrid；只列收过东西的，正看着的那个就算空了也留着）；
// 再下面是选中那个来源的全部、尚未归类（待定第 31 张）、分类（第 13 张工单）、作者（第 14 张）、废纸篓（ScopeColumn）。这一栏以后还要放的：
// 知识库（第 34 张工单）：一行放在来源上面（收藏的来源再多也不会把它挤下去），进去以后下面那一栏换成
// 知识库自己的知识树、最近更新、待归类和主干（KnowledgeScope）；⌘1 是它。底部正在进行的任务由外壳放进来（tasks）。
// 提示词（提示词第 02 张）：知识库下面一行，进去以后下面那一栏是四类和各组（PromptScope）；⌘2 是它。
// 助手（助手第 06 张）：再下面一行，进去是写过的报告（ReportScope）；⌘3 是它，来源接着往后数。
// 每日检查有几处等着点的，「助手」后面写着几处，点了先去看那张单子（助手第 09 张）。
// 底部是设置（第 21 张）：齿轮，点了到设置（⌘, 也是）。设置是专门的一页（2026-11-18 用户定）：进了设置，整个侧栏换成设置自己的——
// 顶上一行「‹ 返回」（回到进设置之前那一页，⌘[、Esc 也是），下面是搜索设置和分好组的各页（SettingsNav）；来源、底部的齿轮都不出现。
// 侧栏是最上一层：从这里切过去不出「‹」返回按钮。点正在看的来源，回到它的全部；已经在它的全部了，什么都不变。
// 正在看某个分类或废纸篓时点别的来源，到新来源的同一个分类、废纸篓（新原型 外壳.js 的 goSource；nav 的 sourcePage）；图片、GitHub 的分类是自己的一套，和别的来源之间换时到新来源的全部。
// ⌘1–9 按这里列出来的来源切（一排一排从左到右，没列出来的不算），和点那一格一样。
import { useEffect, useRef, type ReactNode, type Ref } from 'react';
import type { Authors } from '../../authors';
import type { Categories } from '../../categories';
import {
  ASSISTANT, assistantPage, categoryOf, checkPage, inAssistant, inKb, inPrompts, inSettings, kbPage, navGo, navLeaveSettings,
  PROMPTS, promptsPage, sourcePage, type Page,
} from '../../nav';
import { NavRow, RowButton } from '../../parts';
import { useCheck } from '../../edits';
import { InboxButton } from '../../inbox';
import { settingsHome, SettingsNav, tabByName } from '../../settings';
import { useKeyText } from '../../shortcuts';
import { SOURCES, sourceById } from '../../sources';
import { KnowledgeScope } from './KnowledgeScope';
import { useOpenBranches } from './openBranches';
import { PromptScope } from './PromptScope';
import { ReportScope } from './ReportScope';
import { ScopeColumn } from './ScopeColumn';
import { SourceGrid } from './SourceGrid';
import { slotFor } from './slotKey';
import type { WindowShell } from '../../bridge';
import './sidebar.css';

const NONE: ReadonlyMap<number, number> = new Map();

export interface SidebarProps {
  /** 现在在看的页面 */
  page: Page;
  /** 哪些来源收过东西（编号） */
  collected: ReadonlySet<string>;
  /** 各来源一共几条：来源那一格的悬停说明、下面那一栏「全部」右边的数字；未读几条写在列表上面「未读」后面（待定第 151 张） */
  totals?: ReadonlyMap<string, number>;
  /** 各来源废纸篓里几条（废纸篓右边的数字；第 15 张工单） */
  trashed?: ReadonlyMap<string, number>;
  /** 各来源归档的几个 */
  archived?: ReadonlyMap<string, number>;
  /** 各来源尚未归类几条（「尚未归类」右边的数字，待定第 31 张） */
  unsorted?: ReadonlyMap<string, number>;
  /** 分类 */
  categories: Categories;
  /** 现在这个来源里各分类几条 */
  categoryCounts?: ReadonlyMap<number, number>;
  /** 正拖着内容（分类是落点） */
  dragging?: boolean;
  /** 拖着的内容现在在哪个落点上（cat:3、newcat），不在是 null */
  dragOver?: string | null;
  /** 现在这个来源的作者 */
  authors: Authors;
  /** 知识库那一页的下半截自己问它要数据 */
  shell: WindowShell;
  /** 收件箱里还有几条 */
  inbox: number;
  /** 底部设置上面那几块（「开始使用」清单、正在进行的任务）；没有是 null */
  tasks?: ReactNode;
  /** 点了「隐藏侧栏」 */
  onToggle(): void;
  /** 侧栏这一整块（浮出来时看鼠标、焦点在不在它里面） */
  ref?: Ref<HTMLElement>;
}

export function Sidebar(props: SidebarProps) {
  const { page, collected, totals, trashed, archived, unsorted, categories, categoryCounts, dragging = false, dragOver = null, authors } = props;
  const { shell, inbox, tasks, onToggle, ref } = props;
  const key = useKeyText();
  const branchesOpen = useOpenBranches(categories.all ?? [], categoryOf(page));
  // 收进第一条时那一行出现；正看着它时，就算里面的都删光了也留着（不在眼前消失）。
  // GitHub 一个都没有时也能从「开始使用」过去填用户名（GitHub这条线第 19 张）：正看着它就列出来
  const before = useRef<ReadonlySet<string>>(new Set());
  const shown = SOURCES.filter((s) => collected.has(s.id) || (s.id === page.source && (s.row || before.current.has(s.id))));
  before.current = new Set(shown.map((s) => s.id));
  const inside = inKb(page);
  const open = (id: string) => navGo(sourcePage(page, id), { root: true });
  // 知识库底下自成一行的（GitHub），和放进格子里的
  const [rows, tiles] = [shown.filter((s) => s.row), shown.filter((s) => !s.row)];
  // ⌘1–9 从上到下：知识库、提示词、助手，再往下是来源
  const waiting = useCheck(shell)?.left ?? 0, assistant = waiting ? checkPage() : assistantPage();
  const apart = [kbPage(), promptsPage(), assistant], firstSlot = apart.length + 1;
  useSlotKeys([...apart.map((to) => () => navGo(to, { root: true })), ...[...rows, ...tiles].map((s) => () => open(s.id))]);
  const source = !inside && shown.some((s) => s.id === page.source) ? sourceById(page.source) : undefined;
  const top = (
    <div className="sb-top">
      <RowButton icon="sidebar" iconSize="lg" label="隐藏侧栏" shortcut={key('toggleSidebar')} onClick={onToggle} />
    </div>
  );
  if (inSettings(page)) {
    return (
      <nav ref={ref} className="sb" aria-label="设置">
        {top}
        <div className="sb-nav">
          <NavRow icon="back" label="返回" data-leave="" onClick={() => navLeaveSettings()} />
        </div>
        <SettingsNav current={tabByName(page.path[0])} />
      </nav>
    );
  }
  return (
    <nav ref={ref} className="sb" aria-label="侧栏">
      {top}
      <div className="sb-nav">
        <NavRow icon="library" label="知识库" tone="accent" data-kb="" data-drop="kb" selected={inside ? 'quiet' : false}
          onClick={() => navGo(kbPage(), { root: true })} />
        <NavRow icon="prompt" label={PROMPTS} tone="accent" data-prompts="" selected={inPrompts(page) ? 'quiet' : false}
          onClick={() => navGo(promptsPage(), { root: true })} />
        <NavRow icon="reply" label={ASSISTANT} tone="accent" data-assistant="" selected={inAssistant(page) ? 'quiet' : false} count={waiting}
          onClick={() => navGo(assistant, { root: true })} />
        {rows.map((s, k) => (
          <NavRow
            key={s.id}
            icon={s.icon}
            label={s.name}
            tone="accent"
            data-source={s.id}
            data-tip={`${s.name} · ${totals?.get(s.id) ?? 0} 条`}
            data-tip-key={`⌘${firstSlot + k}`}
            selected={!inside && page.source === s.id ? 'quiet' : false}
            onClick={() => open(s.id)}
          />
        ))}
        {tiles.length > 0 && (
          <SourceGrid
            sources={tiles}
            current={inside ? null : page.source}
            totals={totals}
            firstSlot={firstSlot + rows.length}
            onOpen={open}
          />
        )}
      </div>
      {inside && <KnowledgeScope shell={shell} page={page} />}
      {inPrompts(page) && <PromptScope shell={shell} />}
      {inAssistant(page) && <ReportScope shell={shell} page={page} />}
      {source && (
        <ScopeColumn
          page={page}
          source={source}
          total={totals?.get(source.id) ?? 0}
          trashed={trashed?.get(source.id) ?? 0}
          archived={archived?.get(source.id) ?? 0}
          unsorted={unsorted?.get(source.id) ?? 0}
          categories={categories}
          counts={categoryCounts ?? NONE}
          branchesOpen={branchesOpen}
          dragging={dragging}
          dragOver={dragOver}
          authors={authors}
        />
      )}
      {tasks}
      <div className="sb-foot">
        <RowButton
          icon="gear"
          iconSize="lg"
          label="设置"
          shortcut={key('openSettings')}
          data-foot="settings"
          onClick={() => navGo(settingsHome(), { root: true })}
        />
        <InboxButton page={page} count={inbox} />
      </div>
    </nav>
  );
}

/** ⌘1–9：侧栏从上到下第几个（知识库、提示词、助手、各来源；菜单、确认框接住的按键不算） */
function useSlotKeys(slots: readonly (() => void)[]) {
  const latest = useRef(slots);
  latest.current = slots;
  useEffect(() => {
    const key = (event: KeyboardEvent) => {
      const slot = slotFor(event);
      if (slot === null || event.defaultPrevented) return;
      event.preventDefault();
      latest.current[slot - 1]?.();
    };
    window.addEventListener('keydown', key);
    return () => window.removeEventListener('keydown', key);
  }, []);
}
