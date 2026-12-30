// 列表那一栏里画哪一页（从 App.tsx 拆出来）：设置、收件箱、知识库、提示词、报告、作者目录各画各的，别的是收藏的列表（children）；
// 后台没开时上面多一行说明，设置里不写，提示词那一页自己摆。
import type { ReactNode } from 'react';
import { toggleAsk } from '../../assistant';
import { AuthorDirectory, type Authors } from '../../authors';
import type { WindowShell } from '../../bridge';
import { InboxPage, type InboxHandle } from '../../inbox';
import { authorPage, navGo, type NavState } from '../../nav';
import { PromptsPage } from '../../prompt-page';
import { ReportList, ReportPage, type ReportPageProps } from '../../report';
import { SettingsPage } from '../../settings';
import type { Source } from '../../sources';
import { KnowledgePages } from './KnowledgePages';
import { OfflineNote } from './OfflineNote';
import type { PaneAt } from './paneOf';
import { openPromptItem } from './promptItem';

interface PaneBodyProps {
  shell: WindowShell;
  nav: NavState;
  at: Omit<PaneAt, 'settings'>;
  /** 设置的哪一页；不在设置里是 null */
  settings: Parameters<typeof SettingsPage>[0]['tab'] | null;
  online: boolean | null;
  inbox: InboxHandle;
  authors: Authors;
  /** 列表是哪个来源的 */
  source: Source;
  /** 收藏的列表在哪个来源：知识树还空着时「前往收藏」去那里 */
  items: string;
  reach(page: string, id: number): void;
  /** 拖着待归类里的一页时，收着的侧栏浮出来 */
  onPeek(on: boolean): void;
  openTab(tab: string): void;
  /** 正看着的那份报告；不是是 null */
  report: Omit<ReportPageProps, 'onAsk'> | null;
  /** 这一栏多宽，是不是正拖着窗口 */
  width: number;
  resizing: boolean;
  children: ReactNode;
}

export function PaneBody(props: PaneBodyProps) {
  const { shell, nav, at, settings, online, inbox, authors, source, items, reach, onPeek, openTab, report, width, resizing, children } = props;
  const { page } = nav, offline = online === false && !settings;
  return (
    <>
      {offline && !at.prompts && <OfflineNote shell={shell} />}
      {settings ? (
        <SettingsPage shell={shell} tab={settings} page={page} online={online} />
      ) : at.inbox ? (
        <InboxPage shell={shell} inbox={inbox} />
      ) : at.kb ? (
        <KnowledgePages {...{ shell, reach, items, onPeek }} path={page.path} />
      ) : at.prompts ? (
        <PromptsPage {...{ shell, width, resizing, openTab }} offline={offline && <OfflineNote shell={shell} icon />}
          onItem={(prompt) => void openPromptItem(shell, reach, prompt)} />
      ) : report ? (
        <ReportPage key={report.feed.id} {...report} onAsk={toggleAsk} />
      ) : at.assistant ? (
        <ReportList shell={shell} onAsk={toggleAsk} />
      ) : at.directory ? (
        <AuthorDirectory authors={authors} word={source.authorWord ?? '作者'} onOpen={(one) => navGo(authorPage(source.id, one.id))} />
      ) : (
        children
      )}
    </>
  );
}
