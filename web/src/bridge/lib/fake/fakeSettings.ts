// 假外框里设置页那几条（照后台 app/Sources/Agent/Window/SettingsRoutes.swift 的样子回）：设置记在内存里，刷新复原。
// 检查经 window.__fakeShell.settings 摆布：资料库占多少、几张没下成、插件上次来是什么时候、改设置失败、某条路先不回。
// 「资料库」页的导入旧推文（第 35 张工单）在 fakeImport.ts，经 settings.oldTweets 摆布；补下载、删掉已下载的（媒体下载第 02 张）在 fakeBackfill.ts，经 settings.backfill 摆布；收藏菜单的导出（媒体下载第 04 张）在 fakeExport.ts，经 settings.exports 摆布；
// 「AI 功能」页的视频转文字那一组（视频转文字第 01 张）在 fakeTranscribe.ts，经 settings.transcribe 摆布。
import { AUTOMATICS, parseAutomatic, type Automatic } from '../automatic';
import { DOWNLOADS_PATH, isPaperName, LIBRARY_PATH, PLUGIN_PATH, RETRY_PATH, SETTINGS_PATH, STORAGE_PATH } from '../settingsProtocol';
import { fakeBackfill, type FakeBackfillControls } from './fakeBackfill';
import { fakeExport, type FakeExportControls } from './fakeExport';
import { fakeTranscribe, type FakeAsr, type FakeTranscribeControls } from './fakeTranscribe';
import { fakeImport, type FakeImportControls } from './fakeImport';
import { fakeStart, type FakeStartControls } from './fakeStart';

/** 和后台 ImageSizes.ofOriginal 同一份（70～95，每档约是原图的几分之几） */
const RATIOS = [
  0.119, 0.121, 0.122, 0.124, 0.126, 0.128, 0.132, 0.137, 0.144, 0.148, 0.156, 0.162, 0.172, 0.182, 0.19, 0.201, 0.212, 0.232, 0.246, 0.278,
  0.309, 0.323, 0.379, 0.422, 0.468, 0.528,
];
const MIN = 70;
const MAX = 95;
/**
 * 和后台 SettingsAPI.mediaSources 同一份：X 能下图片（媒体下载第 01 张）和视频（第 03 张），公众号也是（图片第 04 张、视频第 23 张），
 * 小绿书只下图片（第 19 张），小红书图片（小红书这条线第 03 张）、视频笔记的视频（第 06 张）都能下，抖音只下视频（抖音这条线第 03 张），
 * YouTube 什么都不下、视频在线放（YouTube这条线第 05 张），哔哩哔哩图片、视频都能下（哔哩哔哩这条线第 06 张），
 * Instagram 也是（Instagram这条线第 02 张），网页只下图片
 */
const MEDIA_SOURCES = [
  { id: 'x', images: true, videos: true },
  { id: 'wechat', images: true, videos: true },
  { id: 'wxnote', images: true, videos: false },
  { id: 'xhs', images: true, videos: true },
  { id: 'douyin', images: false, videos: true },
  { id: 'reddit', images: true, videos: true },
  { id: 'youtube', images: false, videos: false, online: true },
  { id: 'bili', images: true, videos: true },
  { id: 'ins', images: true, videos: true },
  { id: 'web', images: true, videos: false },
  { id: 'github', images: true, videos: false },
];
const MB = 1024 * 1024;
/** 和后台 SettingsAPI.isShortcuts 一样 */
const isKeys = (value: unknown): value is Record<string, string> =>
  typeof value === 'object' && value !== null && Object.entries(value).every(([id, combo]) => /^[a-zA-Z]{1,32}$/.test(id) && typeof combo === 'string' && /^((ctrl|alt|shift|cmd)\+){0,4}[A-Za-z0-9]{1,20}$|^$/.test(combo));

export interface FakeSettingsControls {
  imageQuality: number;
  /** 外观（第 37 张工单）：选的纸、调过的纸各调到多少 */
  paper: string;
  paperAlpha: Record<string, number>;
  /** 下载媒体（媒体下载第 01 张）：默认照升级上来的资料库，开着、只勾 X（图片、视频都勾着） */
  mediaDownload: { enabled: boolean; images: string[]; videos: string[] };
  /** 设置里露着「高级」那一页（待定第 37 张）：默认藏着 */
  advanced: boolean;
  /** 改过的快捷键（待定第 40 张）：操作 → 键，没有快捷键的是空字 */
  shortcuts: Record<string, string>;
  /** 导出放哪（下载与导出）：每次询问；导出到的文件夹，空字是「下载」 */
  exportAsk: boolean;
  exportFolder: string;
  /** 公众号列表怎么排 */
  wechatLook: 'rows' | 'cards';
  /** 公众号自动保存、收件箱里的推文自动保存、小红书、抖音、Reddit、YouTube、哔哩哔哩自动保存 */
  wechatAutoSave: boolean;
  inboxTweetAutoSave: boolean;
  xhsAutoSave: boolean;
  douyinAutoSave: boolean;
  redditAutoSave: boolean;
  youtubeAutoSave: boolean;
  biliAutoSave: boolean;
  insAutoSave: boolean;
  /** 普通网页的小圆钮出不出现、右键关掉了的网站（网页这条线第 04 张） */
  webDot: boolean;
  webDotHidden: string[];
  photoFiling: boolean;
  /** 自动做的几样的开关 */
  automatic: Record<Automatic, boolean>;
  libraryPath: string;
  storage: Record<'items' | 'database' | 'cache' | 'models' | 'runtimes' | 'other', number>;
  /** 收藏里的媒体各占多少（统计页第 02 张；算在 storage.items 里面） */
  storageMedia: Record<'image' | 'clip' | 'video' | 'avatar', number>;
  /** 语义搜索索引占多少（统计页第 04 张；算在 storage.database 里面）；null 是升级前数的、没单独数 */
  storageIndex: number | null;
  /** 资料库那块盘还剩多少；null 是读不出来 */
  storageFree: number | null;
  /** 点了几回「重新计算」；storageSlow 是数得慢的大资料库：点了以后一直写着正在重数，检查自己改 storageCount 算数完 */
  storageRecounts: number;
  storageSlow: boolean;
  /** 后台在重数（第 1 段第 46 张）：measuredAt 是给的那份是什么时候数的，null 是一回都没数过（给空的） */
  storageCount: { measuring: boolean; measuredAt: string | null };
  downloads: { failed: number; reasons: { reason: string; count: number }[]; waiting: number; busy: boolean };
  /** version：Chrome 里的插件报到时说的版本，bundled：himind 带的那份（插件跟着himind走第 02 张）；null 是没说 */
  plugin: { seenAt: string | null; savedAt: string | null; version?: string | null; bundled?: string | null; stuck?: boolean };
  /** 改设置时后台回这句错（null 是照常改） */
  rejectChange: string | null;
  /** 导入旧推文（第 35 张工单） */
  oldTweets: FakeImportControls;
  /** 补下载、删掉已下载的（媒体下载第 02 张） */
  backfill: FakeBackfillControls;
  /** 导出整条收藏（媒体下载第 04 张） */
  exports: FakeExportControls;
  /** 视频转文字（视频转文字第 01 张） */
  transcribe: FakeTranscribeControls;
  /** 「开始使用」清单（第 1 段第 36 张第二件） */
  start: FakeStartControls;
  /** 外框叫访达显示了几回 */
  revealed: number;
  /** 收到的改设置的正文 */
  changes: unknown[];
  /** 这条路先不回，等 release */
  hold(path: string): void;
  release(path: string): void;
  /** 点了重试以后：下完了。ok 是 true 时都下好了，false 时照旧没下成 */
  settleRetry(ok: boolean): void;
}

export function fakeSettings(asr: () => FakeAsr): {
  controls: FakeSettingsControls;
  answer(method: string, path: string, body: string | undefined): Promise<{ status: number; body: unknown }> | null;
  reveal(): Promise<{ status: number; body: unknown }>;
  /** 选旧推文数据库文件：外框自己的事，回 oldTweets.pick 摆的那个 */
  pickDatabase(): { status: number; body: unknown };
  /** 导出放哪、在访达里显示导好的：外框自己的事（fakeExport） */
  place(how: { for: 'items' | 'files' | 'setting'; ask: boolean; folder: string }): { status: number; body: unknown };
  revealExported(path: string): { status: number; body: unknown };
} {
  const held = new Map<string, (() => void)[]>();
  const oldTweets = fakeImport();
  const exports = fakeExport();
  const transcribe = fakeTranscribe(asr);
  const start = fakeStart();
  // 删掉已经下好的：「收藏」那一段跟着少，里面的媒体先少视频、再少图片和动图（controls 下面才有，删的时候才读）
  // 总开关关着时，后台只剩 Instagram、GitHub 勾着的那几样在下（Instagram这条线第 04 张、GitHub这条线第 18 张）
  const downloading = ({ enabled, images, videos }: FakeSettingsControls['mediaDownload']) =>
    enabled || [...images, ...videos].some((id) => id === 'ins' || id === 'github');
  const backfill = fakeBackfill(() => downloading(controls.mediaDownload), (bytes) => {
    controls.storage.items = Math.max(0, controls.storage.items - bytes);
    let left = bytes;
    for (const kind of ['video', 'image', 'clip'] as const) {
      const cut = Math.min(left, controls.storageMedia[kind]);
      controls.storageMedia[kind] -= cut;
      left -= cut;
    }
  });
  let retrying: { failed: number; reasons: FakeSettingsControls['downloads']['reasons'] } | null = null;
  const controls: FakeSettingsControls = {
    imageQuality: 80,
    paper: 'white',
    paperAlpha: {},
    mediaDownload: { enabled: true, images: ['x', 'ins'], videos: ['x', 'ins'] },
    advanced: false,
    shortcuts: {},
    exportAsk: false,
    exportFolder: '',
    wechatLook: 'rows',
    wechatAutoSave: false,
    inboxTweetAutoSave: false,
    xhsAutoSave: false,
    douyinAutoSave: false,
    redditAutoSave: false,
    youtubeAutoSave: false,
    biliAutoSave: false,
    insAutoSave: false,
    webDot: true,
    webDotHidden: [],
    photoFiling: true,
    automatic: parseAutomatic(undefined)!,
    libraryPath: '/Users/me/himind资料库',
    storage: { items: 1.62 * 1024 * MB, database: 86 * MB, cache: 214 * MB, models: 0, runtimes: 0, other: 2 * MB },
    storageMedia: { image: 620 * MB, clip: 40 * MB, video: 900 * MB, avatar: 3 * MB },
    storageIndex: 52 * MB,
    storageFree: 380 * 1024 * MB,
    storageRecounts: 0,
    storageSlow: false,
    storageCount: { measuring: false, measuredAt: new Date().toISOString() },
    downloads: { failed: 0, reasons: [], waiting: 0, busy: false },
    // 打开时插件刚来过、18 分钟前存过一条（截图里是「已连接」那个样子）；检查要看别的样子时改这里
    plugin: { seenAt: new Date().toISOString(), savedAt: new Date(Date.now() - 18 * 60_000).toISOString(), version: '0.4.5', bundled: '0.4.5' },
    rejectChange: null,
    oldTweets: oldTweets.controls,
    backfill: backfill.controls,
    exports: exports.controls,
    transcribe: transcribe.controls,
    start: start.controls,
    revealed: 0,
    changes: [],
    hold(path) {
      if (!held.has(path)) held.set(path, []);
    },
    release(path) {
      const waiting = held.get(path) ?? [];
      held.delete(path);
      for (const go of waiting) go();
    },
    settleRetry(ok) {
      const before = retrying ?? { failed: 0, reasons: [] };
      retrying = null;
      controls.downloads = { failed: ok ? 0 : before.failed, reasons: ok ? [] : before.reasons, waiting: 0, busy: false };
    },
  };

  const settings = () => ({
    image_quality: controls.imageQuality,
    image_quality_min: MIN,
    image_quality_max: MAX,
    image_ratios: RATIOS,
    paper: controls.paper,
    paper_alpha: { ...controls.paperAlpha },
    media_download: { enabled: controls.mediaDownload.enabled, images: [...controls.mediaDownload.images], videos: [...controls.mediaDownload.videos] },
    media_sources: MEDIA_SOURCES,
    advanced: controls.advanced,
    shortcuts: { ...controls.shortcuts },
    export_ask: controls.exportAsk,
    export_folder: controls.exportFolder,
    wechat_look: controls.wechatLook,
    wechat_auto_save: controls.wechatAutoSave,
    inbox_tweet_auto_save: controls.inboxTweetAutoSave,
    xhs_auto_save: controls.xhsAutoSave,
    douyin_auto_save: controls.douyinAutoSave,
    reddit_auto_save: controls.redditAutoSave,
    youtube_auto_save: controls.youtubeAutoSave,
    bili_auto_save: controls.biliAutoSave,
    ins_auto_save: controls.insAutoSave,
    web_dot: controls.webDot,
    web_dot_hidden: [...controls.webDotHidden],
    photo_filing: controls.photoFiling,
    automatic: { ...controls.automatic },
  });
  const storage = () => {
    const { measuring, measuredAt } = controls.storageCount;
    const free = controls.storageFree === null ? {} : { free: Math.round(controls.storageFree) };
    if (!measuredAt) return { parts: [], media: [], total: 0, measuring, ...free };
    const parts = Object.entries(controls.storage).map(([name, bytes]) => ({ name, bytes: Math.round(bytes) }));
    const media = Object.entries(controls.storageMedia).map(([name, bytes]) => ({ name, bytes: Math.round(bytes) }));
    const index = controls.storageIndex === null ? {} : { semantic_index: Math.round(controls.storageIndex) };
    return { parts, media, total: parts.reduce((sum, part) => sum + part.bytes, 0), measured_at: measuredAt, measuring, ...index, ...free };
  };
  // 「重新计算」：小的资料库马上数完；数得慢的先给上回的、写着正在重数
  const recount = () => {
    controls.storageRecounts += 1;
    if (controls.storageSlow) controls.storageCount.measuring = true;
    else controls.storageCount = { measuring: false, measuredAt: new Date().toISOString() };
    return { status: 200, body: storage() };
  };
  const downloads = () => ({ ...controls.downloads });
  const plugin = () => {
    const { seenAt, savedAt, version, bundled, stuck } = controls.plugin;
    const times = { ...(seenAt ? { seen_at: seenAt } : {}), ...(savedAt ? { saved_at: savedAt } : {}) };
    return { ...times, ...(version ? { version } : {}), ...(bundled ? { bundled } : {}), ...(stuck ? { stuck } : {}) };
  };

  function change(body: string | undefined) {
    let fields: unknown;
    try {
      fields = JSON.parse(body ?? '');
    } catch {
      return { status: 400, body: { error: '要改的设置不是合法的 JSON' } };
    }
    controls.changes.push(fields);
    if (controls.rejectChange) return { status: 400, body: { error: controls.rejectChange } };
    // 和后台一样：一项不对就整个不改
    const { image_quality: quality, paper, paper_alpha: alphas, media_download: media, advanced, shortcuts } = fields as Record<string, unknown>;
    const { export_ask: exportAsk, export_folder: exportFolder, wechat_look: wechatLook, wechat_auto_save: autoSave } = fields as Record<string, unknown>;
    const { inbox_tweet_auto_save: tweetAutoSave, xhs_auto_save: xhsAutoSave, douyin_auto_save: douyinAutoSave } = fields as Record<string, unknown>;
    const { reddit_auto_save: redditAutoSave, youtube_auto_save: youtubeAutoSave, bili_auto_save: biliAutoSave } = fields as Record<string, unknown>;
    const { ins_auto_save: insAutoSave, web_dot: webDot, web_dot_restore: restore, photo_filing: photoFiling } = fields as Record<string, unknown>;
    const automatic = Object.entries(((fields as Record<string, unknown>).automatic ?? {}) as Record<string, unknown>);
    const bad = (error: string) => ({ status: 400, body: { error } });
    if (quality !== undefined && (!Number.isInteger(quality) || (quality as number) < MIN || (quality as number) > MAX)) return bad('图片质量应为 70～95 的整数');
    if (paper !== undefined && !isPaperName(paper)) return bad(`纸的名字只能是小写字母、数字、连字符：${String(paper)}`);
    const tuned = Object.entries((alphas ?? {}) as Record<string, unknown>);
    if (alphas !== undefined && (typeof alphas !== 'object' || alphas === null || !tuned.every(([name, alpha]) => isPaperName(name) && Number.isInteger(alpha) && (alpha as number) >= 0 && (alpha as number) <= 100)))
      return bad('纸的不透明度要 0～100 的整数');
    const wanted = media as { enabled?: unknown; images?: unknown; videos?: unknown } | undefined;
    if (wanted !== undefined && (typeof wanted?.enabled !== 'boolean' || !Array.isArray(wanted.images) || !Array.isArray(wanted.videos)))
      return bad('下载媒体要写成 {"enabled": true 或 false, "images": [来源编号], "videos": [来源编号]}');
    const ticked = (kind: 'images' | 'videos') => (wanted?.[kind] ?? []) as unknown[];
    const cannot = (['images', 'videos'] as const).flatMap((kind) => ticked(kind).filter((id) => !MEDIA_SOURCES.some((one) => one.id === id && one[kind])))[0];
    if (cannot !== undefined) return bad(`暂不支持下载的来源：${String(cannot)}`);
    if (advanced !== undefined && typeof advanced !== 'boolean') return bad('advanced 要写 true 或 false');
    if (shortcuts !== undefined && !isKeys(shortcuts)) return bad('快捷键要写成「操作: 键」');
    if (exportAsk !== undefined && typeof exportAsk !== 'boolean') return bad('export_ask 要写 true 或 false');
    if (exportFolder !== undefined && (typeof exportFolder !== 'string' || (exportFolder !== '' && !exportFolder.startsWith('/'))))
      return bad('导出到的文件夹要写完整路径（/ 开头），「下载」写空字');
    if (wechatLook !== undefined && wechatLook !== 'rows' && wechatLook !== 'cards') return bad('公众号列表只能是 rows（列表）或 cards（大图）');
    if (autoSave !== undefined && typeof autoSave !== 'boolean') return bad('wechat_auto_save 要写 true 或 false');
    if (tweetAutoSave !== undefined && typeof tweetAutoSave !== 'boolean') return bad('inbox_tweet_auto_save 要写 true 或 false');
    if (xhsAutoSave !== undefined && typeof xhsAutoSave !== 'boolean') return bad('xhs_auto_save 要写 true 或 false');
    if (douyinAutoSave !== undefined && typeof douyinAutoSave !== 'boolean') return bad('douyin_auto_save 要写 true 或 false');
    if (redditAutoSave !== undefined && typeof redditAutoSave !== 'boolean') return bad('reddit_auto_save 要写 true 或 false');
    if (youtubeAutoSave !== undefined && typeof youtubeAutoSave !== 'boolean') return bad('youtube_auto_save 要写 true 或 false');
    if (biliAutoSave !== undefined && typeof biliAutoSave !== 'boolean') return bad('bili_auto_save 要写 true 或 false');
    if (insAutoSave !== undefined && typeof insAutoSave !== 'boolean') return bad('ins_auto_save 要写 true 或 false');
    if (webDot !== undefined && typeof webDot !== 'boolean') return bad('web_dot 要写 true 或 false');
    if (photoFiling !== undefined && typeof photoFiling !== 'boolean') return bad('photo_filing 要写 true 或 false');
    const strange = automatic.find(([name]) => !AUTOMATICS.some((one) => one === name));
    if (strange) return bad(`没有这个开关：${strange[0]}`);
    if (automatic.some(([, on]) => typeof on !== 'boolean')) return bad('automatic 要写成「名字: true 或 false」');
    if (restore !== undefined && typeof restore !== 'string') return bad('要恢复的网站要写域名（文字）');
    if (quality !== undefined) controls.imageQuality = quality as number;
    if (paper !== undefined) controls.paper = paper as string;
    for (const [name, alpha] of tuned) controls.paperAlpha[name] = alpha as number;
    if (advanced !== undefined) controls.advanced = advanced as boolean;
    if (shortcuts !== undefined) controls.shortcuts = { ...shortcuts };
    if (exportAsk !== undefined) controls.exportAsk = exportAsk as boolean;
    if (exportFolder !== undefined) controls.exportFolder = exportFolder as string;
    if (wechatLook !== undefined) controls.wechatLook = wechatLook as 'rows' | 'cards';
    if (autoSave !== undefined) controls.wechatAutoSave = autoSave as boolean;
    if (tweetAutoSave !== undefined) controls.inboxTweetAutoSave = tweetAutoSave as boolean;
    if (xhsAutoSave !== undefined) controls.xhsAutoSave = xhsAutoSave as boolean;
    if (douyinAutoSave !== undefined) controls.douyinAutoSave = douyinAutoSave as boolean;
    if (redditAutoSave !== undefined) controls.redditAutoSave = redditAutoSave as boolean;
    if (youtubeAutoSave !== undefined) controls.youtubeAutoSave = youtubeAutoSave as boolean;
    if (biliAutoSave !== undefined) controls.biliAutoSave = biliAutoSave as boolean;
    if (insAutoSave !== undefined) controls.insAutoSave = insAutoSave as boolean;
    if (webDot !== undefined) controls.webDot = webDot as boolean;
    if (photoFiling !== undefined) controls.photoFiling = photoFiling as boolean;
    for (const [name, on] of automatic) controls.automatic[name as Automatic] = on as boolean;
    if (restore !== undefined) controls.webDotHidden = controls.webDotHidden.filter((site) => site !== restore);
    if (wanted !== undefined) {
      const kept = (kind: 'images' | 'videos') => MEDIA_SOURCES.map((one) => one.id).filter((id) => ticked(kind).includes(id));
      controls.mediaDownload = { enabled: wanted.enabled as boolean, images: kept('images'), videos: kept('videos') };
    }
    return { status: 200, body: settings() };
  }

  function retry() {
    retrying = { failed: controls.downloads.failed, reasons: controls.downloads.reasons };
    controls.downloads = { failed: controls.downloads.failed, reasons: controls.downloads.reasons, waiting: controls.downloads.failed, busy: true };
    return { status: 200, body: downloads() };
  }

  type Reply = { status: number; body: unknown };
  const routes: Record<string, Record<string, (body: string | undefined) => Reply | Promise<Reply>>> = {
    [SETTINGS_PATH]: { GET: () => ({ status: 200, body: settings() }), PUT: change },
    [LIBRARY_PATH]: { GET: () => ({ status: 200, body: { path: controls.libraryPath } }) },
    [STORAGE_PATH]: { GET: () => ({ status: 200, body: storage() }), POST: recount },
    [DOWNLOADS_PATH]: { GET: () => ({ status: 200, body: downloads() }) },
    [RETRY_PATH]: { POST: retry },
    [PLUGIN_PATH]: { GET: () => ({ status: 200, body: plugin() }) },
    ...oldTweets.routes,
    ...backfill.routes,
    ...exports.routes,
    ...transcribe.routes,
    ...start.routes,
  };

  /** 先不回的那几条：等 release 了再算回话（算的是那时候的样子） */
  const later = (path: string, reply: () => Reply | Promise<Reply>) =>
    new Promise<{ status: number; body: unknown }>((resolve) => {
      const waiting = held.get(path);
      if (waiting) waiting.push(() => resolve(reply()));
      else resolve(reply());
    });

  return {
    controls,
    answer(method, path, body) {
      const route = routes[path];
      if (!route) return null;
      const handler = route[method];
      if (!handler) return Promise.resolve({ status: 405, body: { error: `${path} 不收 ${method}` } });
      return later(path, () => handler(body));
    },
    reveal() {
      return later('reveal', () => {
        controls.revealed += 1;
        return { status: 200, body: { path: controls.libraryPath } };
      });
    },
    pickDatabase: oldTweets.pick,
    place: exports.place,
    revealExported: exports.reveal,
  };
}
