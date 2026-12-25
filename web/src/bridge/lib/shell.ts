// 网页这边的外框：经一条通道（himind 里是真外框，后台浏览器里是假外框）向后台要东西、听外框说话。
// 网页别处只认这里的 Shell，不碰通道和消息格式。
import {
  COUNTS_PATH,
  errorText,
  isFields,
  ITEMS_PATH,
  LOGIN_ITEMS_SETTINGS,
  LOOKUP_PATH, RELATED_PATH,
  MAX_COPY,
  parseCounts,
  parseIncoming,
  parseItems,
  parsePage,
  type Binned, type Counts,
  type Incoming,
  type Item,
  type MenuState,
  type Outgoing,
  type Page,
  type PickWhat,
  type Rect,
} from './protocol';
import { parseMediaCounts, parseSemantic, SEMANTIC_MEDIA_PATH, SEMANTIC_PATH, type MediaCounts, type SemanticResults, type SemanticWhat } from './semanticProtocol';
import { settingsApi, type SettingsApi } from './settingsApi';
import { transcribeApi, transcribeRefused, type TranscribeApi } from './transcribeApi';
import { parseWechatVideo, WECHAT_VIDEO_PATH, wechatVideoAddress, wechatVideoBody, type WechatVideo } from './wechatVideoProtocol';
import { DELETE_COMMENTS_PATH, deleteBody, parseDeleted, type CommentPick } from './commentProtocol';
import { localFilesApi, type LocalFilesApi } from './localFilesProtocol';
import { DETAIL_PATH, parseDetail, parseVideo, VIDEO_PATH, videoBody, type Detail, type DetailVideo } from './detailProtocol';
import { NO_MODEL_STATUS, TRANSCRIPT_TRANSLATE_PATH, TRANSLATE_PATH, translateBody } from './translateProtocol';
import { MEDIA_PATH, parseMedia, type MediaDetail } from './mediaProtocol';
import { firstAsk } from './firstAsk';
import type { Transport } from './transport';
import { NOTE_PATH, parseNote, type Note } from './noteProtocol';
import { ARTICLE_PATH, parseSavedArticle, type SavedArticle } from './articleProtocol';
import { parsePaths, PATHS_PATH, type ContentPath } from './pathProtocol';
import { MAX_SAVE_NAME, parseSaved, type ImageFormat } from './saveProtocol';
import { exportApi, type ExportApi } from './exportProtocol';
import { startApi, type StartApi } from './startProtocol';
import { statsApi, type StatsApi } from './statsProtocol';
import { knowledgeShell, type KnowledgeShell } from './knowledge/shell';
import { MARK_PATH, parseMarked, parseTallies, TALLIES_PATH, type Filter, type Mark, type Tallies } from './markProtocol';
import { categoryApi, type CategoryApi } from './categoryApi';
import { AUTHORS_PATH, parseAuthor, parseAuthors, parseProfile, PIN_PATH, PROFILE_PATH, type Author, type Profile } from './authorProtocol';
import { ARCHIVE_PATH, parsePurged, parseUndone, PURGE_PATH, TRASH_PATH, undoable, UNDO_PATH } from './trashProtocol';
import type { PurgePick, Undoable, Undone } from './trashProtocol';
import { aiApi, type AIApi } from './aiApi';
import { chatgptApi, type ChatGPTApi } from './chatgptApi';
import { filingApi, type FilingApi } from './filingProtocol';
import { phoneApi, type PhoneApi } from './phoneApi';
import { starsApi, type StarsApi } from './starsApi';
import { backupApi, type BackupApi } from './backupApi';
import { importApi, type ImportApi } from './importProtocol';
import { COVERS_PATHS, coversApi, type ProjectCoversApi } from './coversProtocol';
import { higithubApi, type HiGitHubApi } from './higithubProtocol';
import { introsApi, INTROS_PATHS, type ProjectIntrosApi } from './introsProtocol';
import { reworkApi, REWORK_PATHS, type ProjectReworkApi } from './reworkProtocol';
import { projectHomeApi, type ProjectHomeApi } from './projectHomeProtocol';
import { projectTagsApi, type ProjectTagsApi } from './projectTagsProtocol';
import { backfillApi, type BackfillApi } from './backfillProtocol';
import { mediaFilesApi, type MediaFilesApi } from './mediaFilesProtocol';
import { parsePicked } from './backupProtocol';
import { setupApi, type SetupApi } from './setupApi';
import { pageImageFile } from './pageImage';

export type { TakeFile, Transport } from './transport';

export type Result<T> =
  | { ok: true; value: T }
  /** offline：后台没开；gone：位置用的那一条已经没有了（撤销时是这一步撤过了、记不住了）；failed：后台开着但这次没要到（回了错、格式对不上）；
   * unset：没设好、出「去设置」；tools：要先下视频下载工具（点「转写」、导出 YouTube 视频，YouTube这条线第 08、09 张） */
  | { ok: false; reason: 'offline' | 'gone' | 'failed' | 'unset' | 'tools'; message: string };

/** 列表的一段从哪里取（WindowAPI.items）：不写是最新的一段 */
export type Position = { before: number } | { after: number } | { around: number } | { until: Date };

export interface PageQuery {
  /** 只要这个来源的；不写是全部 */
  source?: string;
  /** 最多几条（1～MAX_LIMIT） */
  limit: number;
  /** 只要未读、标星的；不写是全部 */
  filter?: Filter;
  /** 只要这个分类里的；'none' 是尚未归类、一个分类都没进的（待定第 31 张）；不写是不管分类 */
  category?: number | 'none';
  /** 只要这个作者的（作者编号，要和 source 一起写）：作者页，按发布时间排，until 也是发布时间 */
  author?: string;
  /** 只要废纸篓里的（第 15 张工单）、只要归档的（'archived'）；不写是不要它们 */
  trash?: Binned;
  /** 搜索（第 18 张工单）：写了词时回话里没有一共几条（total 是 null），用 counts 另外数 */
  search?: SearchFilter;
  /** 按文件名排（第 33 张工单，文件列表；中文按拼音）；不写是按时间。按文件名排时位置（before、after、around）照这个顺序算，没有 until */
  order?: 'name';
  at?: Position;
}

/** 搜什么：几个词（空格隔开，都要有），收藏时间从 from（含）到 to（不含），哪样都可以不写 */
export interface SearchFilter {
  q?: string;
  from?: Date;
  to?: Date;
}

/** 按意思搜（搜索第 05 张，semanticProtocol.ts）：q 要写；comments 是含评论；wait 是向量服务还没起来时等它起来 */
export interface SemanticQuery {
  source?: string;
  category?: number;
  author?: string;
  search: SearchFilter & { q: string };
  comments?: boolean;
  wait?: boolean;
  /** 搜什么（搜索第 07 张）：不写是字 */
  what?: SemanticWhat;
}

export type ShellEvent = Exclude<Incoming, { type: 'response' } | { type: 'show' }>;
/** 外框叫网页打开的那一条（Shell.onShow） */
export type ShowItem = Extract<Incoming, { type: 'show' }>;

/** 作者（后台的 AuthorAPI，第 14 张工单）；作者页的列表、时间轴是 PageQuery 的 author */
export interface AuthorApi {
  /** 一个来源的全部作者（不排顺序） */
  list(source: string): Promise<Result<Author[]>>;
  /** 一个作者的资料卡；这个来源里没有他存的了，reason 是 failed、message 说清楚 */
  profile(source: string, id: string): Promise<Result<Profile>>;
  /** 置顶到侧栏、取消置顶，回改完的样子 */
  pin(source: string, id: string, pinned: boolean): Promise<Result<Author>>;
}

/** 拖进窗口的文件那三样在 localFilesProtocol.ts（电脑上的文件第 01 张） */
export interface Shell extends LocalFilesApi {
  /** 列表的一段，从新到旧，带着它排第几、一共几条 */
  page(query: PageQuery): Promise<Result<Page>>;
  /** 按编号再要几条（后台说它们变了），从新到旧；已经没有了的不在里面 */
  lookup(ids: number[]): Promise<Result<Item[]>>;
  /** 和这个 GitHub 项目相近的几个，最像的在前；没有够像的、没打开语义搜索都是空的 */
  related(id: number): Promise<Result<Item[]>>;
  /** GitHub 首页要的介绍、话题、哪几个是刚收进来的（GitHub这条线第 11 张） */
  projectHome: ProjectHomeApi;
  /** 标签表和 AI 提的建议（第 15 张） */
  projectTags: ProjectTagsApi;
  /** 按意思搜（搜索第 05 张）：排好的一串，最像的在前 */
  semantic(query: SemanticQuery): Promise<Result<SemanticResults>>;
  /** 搜索面板「图片」「视频」后面的数：范围同搜索（不看字） */
  semanticMedia(query: Omit<SemanticQuery, 'wait' | 'what' | 'search'> & { search?: SearchFilter }): Promise<Result<MediaCounts>>;
  /** 时间轴用：一共几条、最近和最早存的时间，edges（从早到晚）夹出来的每一段里各几条 */
  counts(
    query: { source?: string; filter?: Filter; category?: number | 'none'; author?: string; trash?: Binned; search?: SearchFilter; edges: Date[] },
  ): Promise<Result<Counts>>;
  /** 标几条读过、标星（第 12 张工单），回真的变了的那几条；后台也会说它们变了（changed）。
   * quiet：打开一条自己算读过的，不记撤销（第 15 张） */
  mark(ids: number[], change: Mark, options?: { quiet?: boolean }): Promise<Result<Undoable<number[]>>>;
  /** 几条放进废纸篓（trashed 是 false 是放回），回真的变了的那几条（第 15 张工单） */
  trash(ids: number[], trashed: boolean): Promise<Result<Undoable<number[]>>>;
  /** 几个 GitHub 项目归档；恢复是 trash(ids, false) */
  archive(ids: number[]): Promise<Result<Undoable<number[]>>>;
  /** 彻底删除（只删废纸篓里的、归档的），回真删掉的那几条；不能撤 */
  purge(pick: PurgePick): Promise<Result<number[]>>;
  /** 撤一步；撤过了、记不住了 reason 是 gone */
  undo(id: number): Promise<Result<Undone>>;
  /** 各来源各几条：一共、未读、标星，每个分类几条 */
  tallies(): Promise<Result<Tallies>>;
  categories: CategoryApi;
  authors: AuthorApi;
  /** 一条的详情（第 10 张工单）；这一条没有了、只存了链接还没补全，reason 是 gone */
  detail(id: number): Promise<Result<Detail>>;
  /** 一条图文的详情（第 32 张工单，noteProtocol.ts）：全部的图、正文、存下的评论 */
  note(id: number): Promise<Result<Note>>;
  /** 一条视频、文件的详情（第 33 张工单，mediaProtocol.ts）：视频的简介和文字稿、PDF 的页、MD 的全文 */
  /** part：多集的哔哩哔哩视频要看第几集，不写是存的时候在看的 */
  media(id: number, part?: number | null): Promise<Result<MediaDetail>>;
  /** 哔哩哔哩官方播放器的地址（检查里换成本机摆着的假页面，不连外网） */
  playerAddress(address: string): string;
  filing: FilingApi; // 自动放分类没问通的（filingProtocol.ts）
  /** 在访达中显示一条收藏、选中它的 内容.md（公众号这条线第 21 张）：只给编号，外框问后台在哪；挪走了、只存了链接、后台没开 message 说为什么 */
  revealItem(id: number): Promise<Result<{ path: string }>>;
  /** 公众号原版的地址（公众号这条线第 03 张）：详情里装原版的框打开它 */
  pageAddress(id: number): string;
  /** 会动的网页放在框里的地址（网页这条线第 09 张）：后台给的那个；检查里换成一份假网页 */
  liveAddress(address: string): string;
  /** 公众号原版里一段视频的播放地址（公众号这条线第 20 张）：后台按段去微信现取 */
  wechatVideoAddress(id: number, video: string): string;
  /** 问后台这段视频取不取得到：取不到 message 说为什么（删了、原文改了、连不上微信） */
  wechatVideo(id: number, video: string): Promise<Result<WechatVideo>>;
  /** 原版里的一张图在窗口里读哪个地址（看大图、存原尺寸图片用）；不是这一篇原版里存下的图是 null */
  pageImage(id: number, src: string): string | null;
  /** 能看还没接数据的来源（X 以外的；只有检查里的假外框是 true，正式版里藏着，docs/adr/0007） */
  readonly preview: boolean;
  /** 删一条收藏里的几条评论，或者只留作者本人的（第 11 张工单）：立即彻底删，不能撤销；回真删掉的那几条，后台也会说这一条变了 */
  deleteComments(item: number, pick: CommentPick): Promise<Result<string[]>>;
  /** 翻译（第 23 张工单）：part 是 main 或一条评论的推文编号；回重算好的详情。没选翻译用的模型 reason 是 unset */
  translate(item: number, part: string): Promise<Result<Detail>>;
  /** 视频另下一档（媒体下载第 03 张）：file 是 视频/ 里的文件名；马上排进去下，回这个视频现在的样子（在下），下好了详情跟着变 */
  downloadVideo(item: number, file: string, lines: number): Promise<Result<DetailVideo>>;
  /** 视频转文字（视频转文字第 01 张，transcribeApi.ts）：详情里点「转写」、设置里那一组；服务没设好 reason 是 unset */
  transcribe: TranscribeApi;
  /** 后台在不在、有新东西、窗口在不在前台。后台在不在、窗口在不在前台已经知道的，一订上就先告诉一遍 */
  subscribe(listener: (event: ShellEvent) => void): () => void;
  /** 外框叫网页到哪一页、打开哪一条（插件提示里的「在 himind 里看」）。只办一回：himind 刚打开、主界面还没来听时先记着，
   * 第一个来听的拿走（不像 subscribe 那样谁来都再说一遍，免得以后重新挂上时又跳一回） */
  onShow(listener: (show: ShowItem) => void): () => void;
  /** 窗口最上面那一条里的按钮在哪（外框拿其余的空白拖窗口） */
  reportControls(rects: Rect[]): void;
  /** 红绿灯第一颗的圆心摆到哪 */
  placeTraffic(x: number, y: number): void;
  /** 菜单栏「显示」那几项现在怎么写、点不点得了 */
  reportMenu(state: MenuState): void;
  /** 用浏览器打开网上的地址（不是 http、https 的不发：外框也不认） */
  openLink(url: string): void;
  /** 打开系统设置的「登录项与扩展」（待定 07：后台要用户允许时） */
  openLoginItems(): void;
  /** 这几条的 内容.md 在哪（第 17 张工单）：按问的先后，没有了的、文件不在的不在里面 */
  contentPaths(ids: number[]): Promise<Result<ContentPath[]>>;
  /** 公众号的一篇存下了什么：有没有原版、是不是只有试读、没有原版时的正文 */
  savedArticle(id: number): Promise<Result<SavedArticle>>;
  /** 把这段字放进剪贴板（空的、太长的不发：外框也不认） */
  copyText(text: string): void;
  /** 导出一张图（第 20 张工单）：src 是资料库里的原图，name 不带扩展名；folder 是 exports.place 给的（不写是「下载」），回存成的完整路径 */
  saveImage(src: string, format: ImageFormat, name: string, folder?: string): Promise<Result<{ path: string }>>;
  /** 在访达里显示刚存的那张（外框只认它这次存过的） */
  revealSaved(path: string): Promise<Result<{ path: string }>>;
  /** 单独下载、删除已下载的（下载与导出第 03 张） */
  mediaFiles: MediaFilesApi;
}

/** 整扇窗口拿到的外框：Shell 加上设置页用的那几条（列表那些模块只要 Shell） */
export type { AIApi, SettingsApi, TranscribeApi };

export interface WindowShell extends Shell, KnowledgeShell {
  settings: SettingsApi;
  ai: AIApi;
  /** 用 ChatGPT 订阅（本机 AI 工具第 05 张） */
  chatgpt: ChatGPTApi;
  phone: PhoneApi;
  /** 跟着 GitHub 星标（GitHub这条线第 07 张） */
  stars: StarsApi;
  /** 从 HiGitHub 导入（GitHub这条线第 06 张） */
  higithub: HiGitHubApi;
  /** AI 写 GitHub 项目的中文介绍（GitHub这条线第 08 张） */
  intros: ProjectIntrosApi;
  /** 把已有的 GitHub 项目重新整理一遍（GitHub这条线第 16 张） */
  rework: ProjectReworkApi;
  /** 给 GitHub 项目换封面（GitHub这条线第 09 张） */
  covers: ProjectCoversApi;
  backup: BackupApi;
  oldTweets: ImportApi;
  /** 补下载、删掉已下载的（媒体下载第 02 张） */
  backfill: BackfillApi;
  /** 导出整条收藏（媒体下载第 04 张） */
  exports: ExportApi;
  /** 第一次打开时资料库放哪（第 1 段第 36 张） */
  setup: SetupApi;
  /** 侧栏下面的「开始使用」清单（第 1 段第 36 张第二件） */
  start: StartApi;
  /** 设置「统计」（统计页第 01 张） */
  stats: StatsApi;
}

export function createShell(transport: Transport): WindowShell {
  let nextId = 1;
  const waiting = new Map<number, (reply: { status: number; body: unknown }) => void>();
  const listeners = new Set<(event: ShellEvent) => void>();
  const latest: { agent?: ShellEvent; active?: ShellEvent } = {};
  const showListeners = new Set<(show: ShowItem) => void>();
  let unshown: ShowItem | null = null;
  const first = firstAsk();

  transport.listen((raw) => {
    const message = parseIncoming(raw);
    if (!message) return;
    if (message.type === 'response') {
      waiting.get(message.id)?.(message);
      waiting.delete(message.id);
      return;
    }
    if (message.type === 'agent') latest.agent = message;
    if (message.type === 'agent') first.heard(message.online);
    if (message.type === 'active') latest.active = message;
    if (message.type === 'setup') setup.heard(message.library);
    if (message.type === 'show') {
      if (showListeners.size) for (const listener of showListeners) listener(message);
      else unshown = message;
      return;
    }
    for (const listener of listeners) listener(message);
  });
  transport.post({ type: 'ready' });

  /** 发一条要回话的消息（请求、在访达中显示），等外框回 response */
  function ask(message: (id: number) => Outgoing): Promise<{ status: number; body: unknown }> {
    const id = nextId++;
    return new Promise((resolve) => {
      waiting.set(id, resolve);
      transport.post(message(id));
    });
  }

  function read<T>(path: string, reply: { status: number; body: unknown }, parse: (body: unknown) => T | null, what: string): Result<T> {
    const { status, body } = reply;
    if (status === 0) return { ok: false, reason: 'offline', message: errorText(body) ?? '无法连接后台' };
    if (status === 404 && (path === ITEMS_PATH || path === DETAIL_PATH)) return { ok: false, reason: 'gone', message: errorText(body) ?? '这条收藏已不存在' };
    if (status === NO_MODEL_STATUS && (path === TRANSLATE_PATH || path === TRANSCRIPT_TRANSLATE_PATH)) return { ok: false, reason: 'unset', message: errorText(body) ?? '未选择翻译模型' };
    if (status === NO_MODEL_STATUS && [...INTROS_PATHS, ...REWORK_PATHS].includes(path)) {
      return { ok: false, reason: 'unset', message: errorText(body) ?? '未选择生成中文介绍的模型' };
    }
    if (status === NO_MODEL_STATUS && COVERS_PATHS.includes(path)) return { ok: false, reason: 'unset', message: errorText(body) ?? '未选择图片生成模型' };
    // 转文字：点「转写」、几条一起转（第 04 张）没设好用什么转，点「校对」（第 05 张）没给「校对」分模型，都出「去设置」；没下视频下载工具的问一句
    const refused = transcribeRefused(path, status, errorText(body));
    if (refused) return refused;
    if (status === 410 && path === UNDO_PATH) return { ok: false, reason: 'gone', message: errorText(body) ?? '这一步已撤销' };
    if (status !== 200) return { ok: false, reason: 'failed', message: errorText(body) ?? `后台返回错误（${status}）` };
    const value = parse(body);
    return value === null ? { ok: false, reason: 'failed', message: `无法读取后台返回的${what}` } : { ok: true, value };
  }

  /** 要一回，读成 T；参数照后台认的写（逗号不转义，和样例一样） */
  async function get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what = '列表'): Promise<Result<T>> {
    const query = params.filter((part) => part !== null).join('&');
    const full = query ? `${path}?${query}` : path;
    return read(path, await first.ask(() => ask((id) => ({ type: 'request', id, method: 'GET', path: full }))), parse, what);
  }

  async function send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>> {
    return read(path, await ask((id) => ({ type: 'request', id, method, path, body: JSON.stringify(body) })), parse, what);
  }

  /** 叫外框用 Chrome 打开一个地址；没装 Chrome 回原因 */
  const openInChrome = async (url: string): Promise<Result<true>> =>
    read('chrome', await ask((id) => ({ type: 'chrome', id, url })), (body) => (isFields(body) ? true : null), '回话');
  const settings = settingsApi({ get, send, ask, read, openInChrome });
  const ai = aiApi({ get, send });
  const chatgpt = chatgptApi({ get, send });
  const phone = phoneApi({
    get,
    send,
    open: (url) => transport.post({ type: 'open', url }),
    openInChrome,
  });
  const stars = starsApi({ get, send });
  const pick = async (what: PickWhat): Promise<Result<string | null>> => {
    const picked = read('pick', await ask((id) => ({ type: 'pick', id, what })), parsePicked, what === 'folder' ? '所选文件夹' : '所选文件');
    return picked.ok ? { ok: true, value: picked.value.path } : picked;
  };
  const backup = backupApi({ get, send, pickFolder: () => pick('folder') });
  const higithub = higithubApi({ get, send, pick: () => pick('higithub-export') }), intros = introsApi({ get, send }), rework = reworkApi({ get, send });
  const projectHome = projectHomeApi({ get, send }), projectTags = projectTagsApi({ get, send });
  const covers = coversApi({ get, send, pick: () => pick('cover-image') });
  const oldTweets = importApi({ get, send, pick: () => pick('tweet-database') });
  const backfill = backfillApi({ get, send });
  const mediaFiles = mediaFilesApi({ send });
  const setup = setupApi({ ask, read: (reply, parse, what) => read('library', reply, parse, what) });
  const start = startApi({ get, send });
  const stats = statsApi({ get });
  const knowledge = knowledgeShell({ get, send });
  const exports = exportApi({ get, send, ask, read });
  const source = (name: string | undefined) => (name === undefined ? null : `source=${encodeURIComponent(name)}`);
  const only = (filter: Filter | undefined) => (filter === undefined ? null : `filter=${filter}`);
  const inside = (category: number | 'none' | undefined) => (category === undefined ? null : `category=${category}`);
  const by = (author: string | undefined) => (author === undefined ? null : `author=${encodeURIComponent(author)}`);
  const binned = (trash: Binned | undefined) => (trash === 'archived' ? 'archived=1' : trash ? 'trash=1' : null);
  const searched = (search: SearchFilter | undefined) => [
    search?.q?.trim() ? `q=${encodeURIComponent(search.q.trim())}` : null,
    search?.from ? `from=${search.from.getTime()}` : null,
    search?.to ? `to=${search.to.getTime()}` : null,
  ];
  const categories = categoryApi({ get, send });
  const authors: AuthorApi = {
    list: (name) => get(AUTHORS_PATH, [source(name)], parseAuthors, '作者'),
    profile: (name, id) => get(PROFILE_PATH, [source(name), `id=${encodeURIComponent(id)}`], parseProfile, '作者资料'),
    pin: (name, id, pinned) => send('POST', PIN_PATH, { source: name, id, pinned }, parseAuthor, '作者'),
  };

  return {
    page({ source: name, limit, filter, category, author, trash, search, order, at }) {
      return get(ITEMS_PATH, [source(name), `limit=${limit}`, by(author), inside(category), only(filter), binned(trash), ...searched(search), order ? `order=${order}` : null, at ? position(at) : null], parsePage);
    },
    lookup(ids) {
      return get(LOOKUP_PATH, [`ids=${ids.join(',')}`], parseItems);
    },
    related: (id) => get(RELATED_PATH, [`id=${id}`], parseItems, '相近的项目'),
    semantic({ source: name, category, author, search, comments, wait, what }) {
      const asked = what && what !== 'text' ? `what=${what}` : null;
      return get(SEMANTIC_PATH, [source(name), by(author), inside(category), ...searched(search), asked, comments ? 'comments=1' : null, wait ? 'wait=1' : null], parseSemantic, '搜索结果');
    },
    semanticMedia({ source: name, category, author, search, comments }) {
      return get(SEMANTIC_MEDIA_PATH, [source(name), by(author), inside(category), ...searched({ ...search, q: '' }), comments ? 'comments=1' : null], parseMediaCounts, '搜索范围');
    },
    counts({ source: name, filter, category, author, trash, search, edges }) {
      const parts = [source(name), by(author), inside(category), only(filter), binned(trash), ...searched(search)];
      return get(COUNTS_PATH, [...parts, edges.length ? `edges=${edges.map((at) => at.getTime()).join(',')}` : null], parseCounts);
    },
    mark(ids, change, { quiet = false } = {}) {
      return send('POST', MARK_PATH, { ids, ...change, ...(quiet ? { quiet } : {}) }, undoable(parseMarked), '标记');
    },
    trash(ids, trashed) {
      return send('POST', TRASH_PATH, { ids, trashed }, undoable(parseMarked), '废纸篓');
    },
    archive(ids) {
      return send('POST', ARCHIVE_PATH, { ids, archived: true }, undoable(parseMarked), '归档');
    },
    purge(pick) {
      return send('POST', PURGE_PATH, 'ids' in pick ? { ids: pick.ids } : { source: pick.source }, parsePurged, '彻底删除');
    },
    undo(id) {
      return send('POST', UNDO_PATH, { undo: id }, parseUndone, '撤销');
    },
    tallies() {
      return get(TALLIES_PATH, [], parseTallies, '条数');
    },
    categories,
    authors,
    detail(id) {
      return get(DETAIL_PATH, [`id=${id}`], parseDetail, '详情');
    },
    note(id) {
      return get(NOTE_PATH, [`id=${id}`], parseNote, '图文的详情');
    },
    media(id, part = null) {
      return get(MEDIA_PATH, [`id=${id}`, ...(part === null ? [] : [`part=${part}`])], parseMedia, '视频、文件的详情');
    },
    playerAddress: (address) => transport.playerAddress?.(address) ?? address,
    filing: filingApi({ get, send }),
    ...localFilesApi({
      get,
      transport,
      openOriginal: async (item) => read('reveal', await ask((id) => ({ type: 'reveal', id, what: 'original', item })), parseSaved, '文件位置'),
    }),
    revealItem: async (item) => read('reveal', await ask((id) => ({ type: 'reveal', id, what: 'item', item })), parseSaved, '文件位置'),
    pageAddress: (id) => transport.pageAddress?.(id) ?? `himind://page/${id}/${encodeURIComponent('原版.html')}`,
    liveAddress: (address) => transport.liveAddress?.(address) ?? address,
    wechatVideoAddress: (id, video) => transport.wechatVideoAddress?.(id, video) ?? wechatVideoAddress(id, video),
    wechatVideo: (id, video) => send('POST', WECHAT_VIDEO_PATH, wechatVideoBody(id, video), parseWechatVideo, '公众号视频'),
    pageImage: (id, src) => (transport.pageImage ? transport.pageImage(id, src) : pageImageFile(id, src)),
    preview: transport.preview === true,
    deleteComments(item, pick) {
      return send('POST', DELETE_COMMENTS_PATH, deleteBody(item, pick), parseDeleted, '删除评论的结果');
    },
    translate: (item, part) => send('POST', TRANSLATE_PATH, translateBody(item, part), parseDetail, '翻译结果'),
    downloadVideo: (item, file, lines) => send('POST', VIDEO_PATH, videoBody(item, file, lines), parseVideo, '视频下载'),
    transcribe: transcribeApi({ get, send }),
    subscribe(listener) {
      listeners.add(listener);
      if (latest.agent) listener(latest.agent);
      if (latest.active) listener(latest.active);
      return () => listeners.delete(listener);
    },
    onShow(listener) {
      showListeners.add(listener);
      const pending = unshown;
      unshown = null;
      if (pending) listener(pending);
      return () => showListeners.delete(listener);
    },
    reportControls(rects) {
      transport.post({ type: 'controls', rects });
    },
    placeTraffic(x, y) {
      transport.post({ type: 'traffic', x, y });
    },
    reportMenu(state) {
      transport.post({ type: 'menu', ...state });
    },
    openLink(url) {
      if (/^https?:\/\/[^/]/i.test(url)) transport.post({ type: 'open', url });
    },
    openLoginItems() {
      transport.post({ type: 'open', url: LOGIN_ITEMS_SETTINGS });
    },
    contentPaths(ids) {
      return get(PATHS_PATH, [`ids=${ids.join(',')}`], parsePaths, '文件路径');
    },
    savedArticle(id) {
      return get(ARTICLE_PATH, [`id=${id}`], parseSavedArticle, '文章');
    },
    copyText(text) {
      if (text && text.length <= MAX_COPY) transport.post({ type: 'copy', text });
    },
    async saveImage(src, format, name, folder) {
      const short = name.slice(0, MAX_SAVE_NAME) || '图片';
      return read('save', await ask((id) => ({ type: 'save', id, src, format, name: short, ...(folder && { folder }) })), parseSaved, '导出图片的结果');
    },
    revealSaved: async (path) => read('reveal', await ask((id) => ({ type: 'reveal', id, what: 'saved', path })), parseSaved, '文件位置'),
    settings, ai, chatgpt, phone, stars, higithub, intros, rework, projectHome, projectTags, covers, backup, oldTweets, backfill, mediaFiles, exports, setup,
    start, stats,
    ...knowledge,
  };
}

function position(at: Position): string {
  if ('before' in at) return `before=${at.before}`;
  if ('after' in at) return `after=${at.after}`;
  if ('around' in at) return `around=${at.around}`;
  return `until=${at.until.getTime()}`;
}
