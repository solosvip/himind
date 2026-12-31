// 导航模块：现在在哪一页、详情开着哪条、前进后退（DESIGN.md「交互」返回）。对外只有这一个入口。
export {
  ASSISTANT, assistantPage, AUTHOR, authorOf, authorPage, binPage, CATEGORY, canGo, categoryOf, categoryPage, CHECK, checkPage, directoryPage,
  editOf, editPage, editsPage, INBOX, inboxPage, ARCHIVE, inArchive, inAssistant, inBin, inCheck, inDirectory, inEdits, inInbox,
  inKb, inPrompts, inSearch, inSettings, inTrash, KB, kbPage, ORIGINAL, originalPage, pageKey, PROMPTS,
  promptsPage, reportOf, reportPage, SEARCH, searchPage, searchText, SETTINGS, sourcePage, topicAt, TRASH, UNSORTED, inUnsorted, unsortedPage,
} from './lib/history';
export type { NavState, Page, Trail } from './lib/history';
export {
  navBack, navBeforeChange, navBeforeTrail, navFollow, navForward, navGo, navLeaveSettings, navOpen, navReload, navReplace, navReturn, useNav,
} from './lib/navStore';
export { reachItem } from './lib/reachItem';
