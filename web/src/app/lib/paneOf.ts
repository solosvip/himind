// 列表那一栏现在是哪一页，照它挑这一栏的样子（shell.css 里几种栏）和标题后面写几条：设置、提示词不写；收件箱、知识库的条目、写过的报告、作者目录各写各的（一份报告、改过的一批不写）；
// 收藏的列表写这一页一共几条（作者页不写，资料卡里有；没数好不写）。
export interface PaneAt {
  settings: boolean;
  inbox: boolean;
  kb: boolean;
  prompts: boolean;
  /** 写过的报告、一份报告、改过的一批；lane：点名改的一批，一条一条的，和收藏的列表一个排法 */
  assistant: boolean;
  lane: boolean;
  directory: boolean;
}

interface PaneCounts {
  inbox: number;
  kb: number | undefined;
  reports: number | undefined;
  directory: number | undefined;
  list: number | undefined;
}

/** look 是列表的来源长什么样（sources 的 look）；一条一条的（推文、文章、文件、一起搜的结果）那一栏都叫 lane，没有时间轴的（只有推文有）加 lane-none；卡片墙各叫各的 */
export function paneOf(at: PaneAt, look: string, counts: PaneCounts): { className: string; count: number | undefined } {
  if (at.settings) return { className: 'list-pane settings-pane', count: undefined };
  if (at.inbox) return { className: 'list-pane inbox-pane', count: counts.inbox };
  if (at.kb) return { className: 'list-pane kb-pane', count: counts.kb };
  if (at.prompts) return { className: 'list-pane prompt-pane', count: undefined };
  if (at.lane) return { className: 'list-pane lane-pane lane-none', count: undefined };
  if (at.assistant) return { className: 'list-pane report-pane', count: counts.reports };
  if (at.directory) return { className: 'list-pane dir-pane', count: counts.directory };
  const wall = look === 'gallery' ? 'gallery-pane' : look === 'video' || look === 'project' ? 'video-pane' : null;
  const pane = wall ?? (look === 'tweet' ? 'lane-pane' : 'lane-pane lane-none');
  return { className: `list-pane ${pane}`, count: counts.list };
}
