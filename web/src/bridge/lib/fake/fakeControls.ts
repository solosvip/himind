// 检查经 window.__fakeShell 摆布假外框的那些（fakeShell.ts 造它、挂到 window 上）：关掉、开起后台，新存、重新抓取一条，压着回话，
// 各页的假后台（设置、AI 模型、翻译、备份……）各自的那一份。只是类型，从 fakeShell.ts 单拿出来（那个文件快 500 行了）。
import type { FakeArticles } from './fakeArticle';
import type { Category } from '../categoryProtocol';
import type { Note } from '../noteProtocol';
import type { Adding, AddSummary } from '../localFilesProtocol';
import type { Command, Outgoing, WireItem } from '../protocol';
import type { FakeAIControls } from './fakeAI';
import type { FakeBackupControls } from './fakeBackup';
import type { FakeExtractControls } from './fakeExtract';
import type { FakeStudyControls } from './fakeStudy';
import type { FakeDetailBackupFiles } from './fakeDetailBackup';
import type { FakeFilingControls } from './fakeFiling';
import type { FakeLocalControls } from './fakeLocal';
import type { FakeMediaFilesControls } from './fakeMediaFiles';
import type { FakePhoneControls } from './fakePhone';
import type { FakeSaves } from './fakeSaves';
import type { FakeSettingsControls } from './fakeSettings';
import type { FakeStatsAI, FakeStatsKnowledge, FakeStatsService } from './fakeStats';
import type { FakeTelegramControls } from './fakeTelegram';
import type { FakeHiGitHubControls } from './fakeHiGitHub';
import type { FakeAutoTranslateControls } from './fakeAutoTranslate';
import type { FakeIntrosControls } from './fakeIntroWriting';
import type { FakeReworkControls } from './fakeRework';
import type { FakeProjectHomeControls } from './fakeProjectHome';
import type { FakeProjectTagsControls } from './fakeProjectTags';
import type { FakeCoversControls } from './fakeProjectCovers';
import type { FakeAssistantControls } from './fakeAssistant';
import type { FakeEditsControls } from './fakeEdits';
import type { FakeReportsControls } from './fakeReports';
import type { FakePromptsControls } from './fakePrompts';
import type { FakeStarsControls } from './fakeStars';
import type { FakeTranslateControls } from './fakeTranslate';
import type { FakeVideoControls } from './fakeVideo';
import type { FakeWechatVideoControls } from './fakeWechatVideo';
import type { FakePace } from './pace';

export interface FakeShellControls {
  /** 编造数据读好了（读不到时 problem 写着为什么） */
  loaded: boolean;
  problem: string | null;
  /** 网页发给外框的每一条 */
  sent: Outgoing[];
  /** 删掉过的评论（第 11 张工单） */
  deletedComments: ReadonlySet<string>;
  /** 看大图里存过、在访达里显示过的图（第 20 张工单）；failure 写上原因演存不成 */
  saves: FakeSaves;
  /** 在访达中显示过的收藏（本机视频、文件的「O」第 33 张工单；详情「文件路径」那一行，公众号这条线第 21 张），先显示的在前 */
  revealed: number[];
  /** 后台现在「存着」的，最近存的在前 */
  items: WireItem[];
  /** 后台现在的分类，照侧栏的顺序（新原型的那几个，从 1 编号；?empty 时没有） */
  categories: Category[];
  online: boolean;
  /** 没装 Chrome（插件跟着himind走第 01 张）：叫 Chrome 打开扩展程序页时和真外框一样回 409 和原因 */
  chromeMissing: boolean;
  /** 外框的回话晚多少毫秒到（检查页面刚进来、数据还没回来的样子） */
  wait: number;
  /** 会自己往下走的活（转文字、下载、翻译、导出、备份……）：停在这一步、放一步、放开，要看中间那一步的检查都用它（pace.ts 写着有哪些活） */
  pace: FakePace;
  /** approval：后台没开是因为要用户在系统设置的「登录项」里允许（待定 07） */
  approval: boolean;
  /** how：没连上的是哪一种——要用户允许（待定 07），或者后台卡住了、正在叫它重来（待定 33） */
  setOnline(online: boolean, how?: 'approval' | 'restarting'): void;
  /** 窗口到前台（true）、到后台（false） */
  setActive(active: boolean): void;
  /** 插件新存了一条，返回它的编号；wire 里给的（头像、配图、互动数……）照写，没给的照只存了作者和正文的样子 */
  add(fields: { authorHandle: string; lead: string; wire?: Partial<WireItem> }): number;
  /** 重新抓取了一条，正文换成 lead（保存时间不变） */
  refresh(id: number, lead: string): void;
  /** 只存了链接的那条，插件又存了一次：内容换成 wire 里给的，不再待补全（保存时间不变） */
  complete(id: number, wire: Partial<WireItem>): void;
  /** 别处（另一扇窗口、以后的手机、后台自动放分类）改了几条：读过、标星、放进哪些分类；改掉，说这几条变了 */
  /** 从窗口外面改了分类（AI 经本地接口、别的窗口），后台说一句名单变了 */
  categoriesOutside(next: (was: Category[]) => Category[]): void;
  mark(ids: number[], change: Partial<Pick<WireItem, 'read' | 'starred' | 'withheld' | 'categories' | 'ai_categories' | 'maybe_categories' | 'reasons'>>): void;
  /** 点了菜单栏里的一项 */
  command(name: Command): void;
  /** 外框叫网页到 source 那一页、打开 item 这一条（插件提示里点了「在 himind 里看」） */
  show(source: string, item: number): void;
  /** 外框说收拖进来的文件收到哪了、收完了（电脑上的文件第 01 张） */
  localFiles(message: Adding | AddSummary): void;
  /** 回话先压着（像后台慢），resume 时按顺序一起回 */
  pause(): void;
  resume(): void;
  /** ?images=later 时：头像、缩略图都下好了，说这几条变了；返回变了几条 */
  finishImages(): number;
  /** 检查给新存的那条配图用：和编造数据里的图一样画法 */
  picture(seed: number, width: number, height: number): string;
  /** 设置页那几条 */
  settings: FakeSettingsControls;
  /** 设置「模型」：名单、密钥（只在假后台里）、问过什么（第 22 张工单） */
  ai: FakeAIControls;
  /** 翻译：模型那边没成时说什么、问过模型几回（第 23 张工单；只有 setDetail 编的、写了 translatable 的能翻） */
  translate: FakeTranslateControls;
  /** 和助手说过的话、答什么（助手第 05 张） */
  assistant: FakeAssistantControls;
  reports: FakeReportsControls;
  /** 助手改过的几批（助手第 07 张） */
  edits: FakeEditsControls;
  /** 设置里「保存后自动翻译」那几行：几条没翻、翻到哪了（待定第 274 张） */
  autoTranslate: FakeAutoTranslateControls;
  /** 视频另下一档：下不成时说什么、叫过下哪几档（媒体下载第 03 张；只有 setDetail 编的、写了 video 的能下） */
  video: FakeVideoControls;
  /** 公众号原版里的视频（公众号这条线第 20 张）：取不取得到、播放器读哪个地址、问过哪几段 */
  wechatVideo: FakeWechatVideoControls;
  /** 单独下载、删除（下载与导出第 03 张）：几个没下成、问过哪几条 */
  mediaFiles: FakeMediaFilesControls;
  /** 设置「收集」：收件箱看完第一眼是什么样、有没有快捷指令的链接（第 25 张工单） */
  phone: FakePhoneControls;
  /** 自动放分类没问通的那几条（快速决策和技能第 12 张） */
  filing: FakeFilingControls;
  telegram: FakeTelegramControls;
  /** 跟着 GitHub 星标：点过几个、出了什么问题（GitHub这条线第 07 张） */
  stars: FakeStarsControls;
  higithub: FakeHiGitHubControls;
  /** AI 写 GitHub 项目的介绍（GitHub这条线第 08 张） */
  intros: FakeIntrosControls;
  /** 整理提示词（提示词第 01 张）：整理到哪了、找完什么样 */
  prompts: FakePromptsControls;
  /** 给 GitHub 项目换封面（GitHub这条线第 09 张） */
  covers: FakeCoversControls;
  /** GitHub 首页：哪几个是刚收进来的、介绍写到哪了（GitHub这条线第 11 张） */
  projectHome: FakeProjectHomeControls;
  /** 标签表和待确认的建议（GitHub这条线第 15 张） */
  projectTags: FakeProjectTagsControls;
  /** 重新整理项目（GitHub这条线第 16 张） */
  rework: FakeReworkControls;
  /** 设置「备份」：设过密码没有、目的地、选文件夹回哪个（第 27 张工单） */
  backup: FakeBackupControls;
  /** 本地模型、本地处理一上来是什么样（第 34 张工单） */
  local: FakeLocalControls;
  /** 知识库的拆解（fakeExtract.ts） */
  extract: FakeExtractControls;
  /** 自动读取（fakeStudy.ts） */
  study: FakeStudyControls;
  /** 沉淀在后台把正开着的主题的段落重写了；回原来的字 */
  rewriteTopic(): Record<string, string>;
  /** 沉淀更新最后打开的那个主题，没做成 */
  failTopic(why: string): void;
  /** 知识库变了，带着动过的号（r 开头是读完一条收藏写进去的那一回） */
  kbChanged(ids?: string[]): void;
  /** 公众号的一篇存下了什么（第 18 张）：没写的都有原版、不是试读 */
  articles: FakeArticles;
  /** 统计页「AI 处理」回什么（统计页第 03 张，fakeStats.ts） */
  statsAI: FakeStatsAI;
  /** 统计页「知识库」回什么，null 是一次都没拆过（知识库第 08 张） */
  statsKnowledge: FakeStatsKnowledge | null;
  /** 统计页「后台与备份」的后台那一行（统计页第 05 张） */
  statsService: FakeStatsService;
  /** 这一条的详情换成自己编的（照后台回的样子写，app/Tests/Samples/WindowMessages.json 的 detail）；说这一条变了 */
  setDetail(id: number, wire: unknown): void;
  /** 这一条的这几张图、几个视频只在备份里（备份整理第 10 张，fakeDetailBackup.ts）：详情带上，整理备份里记一行；说这一条变了 */
  detailBackup(id: number, files: FakeDetailBackupFiles): void;
  /** 图文那一条的详情改几样（检查要一条正文很长的，看左右排时右边一栏自己滑）；说这一条变了 */
  patchNote(id: number, patch: Partial<Note>): void;
  /** 给一条加上图文详情（加进来的公众号小绿书，公众号这条线第 08 张） */
  putNote(note: Note): void;
  /** 给一条加上视频详情（照后台的样子写：加进来的抖音视频，抖音这条线第 03 张）；YouTube 的顺带编一份它的详情（标题简介能翻、数字那一行，YouTube这条线第 05 张） */
  putMedia(detail: Record<string, unknown> & { id: number; kind: 'video' }): void;
}

declare global {
  interface Window {
    __fakeShell?: FakeShellControls;
    HMC?: unknown;
    /** 新原型的小工具（基础.js）；编作者的那份只用它写互动数，这里不读基础.js，给一个原样回数的 */
    HM?: { num(n: number): number | string };
  }
}
