// 假外框：不在 himind 里时（后台浏览器里的检查、开发时）接它，照真外框的样子回话（app/Sources/Shell/Bridge.swift）：
// 只转列表那几条路（照后台的样子回，fakePages.ts；标记、数条数在 fakeMarks.ts，分类在 fakeCategories.ts，废纸篓在 fakeTrash.ts，撤销记录在 fakeUndo.ts）、后台没开时回 status 0、后台起来后让网页全部重取。数据是新原型的编造数据（第 13 张决策票），
// 从网页所在位置的 ../新原型/ 读：检查把打包好的网页放在 /web/、新原型放在 /新原型/。
// 检查经 window.__fakeShell 摆布它：关掉、开起后台，新存一条、重新抓取一条，窗口到前台、后台，点菜单栏里的一项，看网页发过什么（新原型的检查改写过来时问它「后台收到了什么」），
// 把回话先压着再一起放（看回话到的那一下画面跳不跳）。设置页那几条在 fakeSettings.ts（__fakeShell.settings 摆布它）。
// 网址后面加 ?empty：一条都还没收过（看侧栏只列收过东西的来源）；加 ?many=10000：把推文复制到这么多条（看长列表往上往下接着装）；
// 加 ?agent=late：窗口比后台早起来一步，一打开就问的那一串都没连上，过一会儿才说后台在（装好新版后头一回打开就是这样）；
// 加 ?images=later：头像、缩略图都还没下好（地址是 null），finishImages() 时一起下好、说这几条变了（看占位和第一次出现时淡入）；
// 加 ?paused：回话一开始就压着，resume() 时才回（看列表第一次到的那一下：自动打开第一条直接摆好）；
// 加 ?rush：假后台里会自己往下走的活一步不等，检查里开的页都带着；要看中间那一步的用 __fakeShell.pace 停住（pace.ts）；
// 加 ?authors=many：再读新原型编的一千多位作者、五千多条推文（数据-生成.js，看作者目录、侧栏作者多的时候）。
// 加 ?sources=all：X 以外的来源也收着（第 31 张起：公众号、Reddit、网页的文章和阅读页，prototypeArticles.ts；第 32 张：小红书、Instagram 的图文和详情，prototypeNotes.ts；
// 第 33 张：抖音、哔哩哔哩、YouTube、本机视频和 PDF、MD 文件，prototypeMedia.ts，拖进窗口的文件也收，fakeMedia.ts）；这些来源正式版里藏着，
// 假外框说能看（Transport.preview）；再加 ?live 就照正式版的样子不让看（看它们真藏起来了）。
// 知识库（fakeKnowledge.ts 起的几份）、拆解（fakeExtract.ts）、本地模型和本地处理（fakeLocal.ts）一直有，和正式版一样。
import { CATEGORIES_PATH, FILE_PATH, REMOVE_PATH, SHELVE_PATH } from '../categoryProtocol';
import { MARK_PATH } from '../markProtocol';
import type { Outgoing, WireItem } from '../protocol';
import type { Transport } from '../shell';
import { ARCHIVE_PATH, TRASH_PATH, UNDO_PATH } from '../trashProtocol';
import { withImageCategories } from './fakeCategories';
import { fakeCategoryShelf } from './fakeCategoryShelf';
import { fakeAuthors, type PrototypeProfile } from './fakeAuthors';
import { DELETE_COMMENTS_PATH } from '../commentProtocol';
import { DETAIL_PATH } from '../detailProtocol';
import { fakeComments } from './fakeComments';
import { answerArticle } from './fakeArticle';
import { answerPaths, revealFile } from './fakePaths';
import { fakeSaves } from './fakeSaves';
import { FAKE_LOCAL_SPEECH, fakeVideo } from './fakeVideo';
import { fakeWechatVideo } from './fakeWechatVideo';
import { fakeMediaFiles } from './fakeMediaFiles';
import { transcribeMissing } from './fakeTranscribe';
import { answerDetail, type PrototypeAuthor, type PrototypeExtras } from './fakeDetail';
import { answerMarks } from './fakeMarks';
import { answerStats, fakeStatsAI, fakeStatsKnowledge, fakeStatsService } from './fakeStats';
import { answerList } from './fakePages';
import { fakeSettings } from './fakeSettings';
import { answerTrash } from './fakeTrash';
import { createUndoLog } from './fakeUndo';
import { picture } from './pictures';
import { manyItems, prototypeCategories, prototypeExtras, prototypeItems } from './prototypeItems';
import { prototypeArticles } from './prototypeArticles';
import { fakeNotes } from './fakeNotes';
import { fakeImages } from './fakeImages';
import { putProjectPage } from './fakeProjectPage';
import { fakeProjects, PROJECT_KINDS, withProjectCategories } from './fakeProjects';
import { prototypeNotes } from './prototypeNotes';
import { fakeImport, fakeKindsReply } from './fakeLocalFiles';
import { LOCAL_KINDS_PATH } from '../localFilesProtocol';
import { fakeMedia } from './fakeMedia';
import { prototypeMedia } from './prototypeMedia';
import { putYouTube } from './prototypeYouTube';
import { fakeAI } from './fakeAI';
import { fakeFiling } from './fakeFiling';
import { fakePhone } from './fakePhone';
import { fakeBackup } from './fakeBackup';
import { fakeDetailBackup } from './fakeDetailBackup';
import { fakeTelegram } from './fakeTelegram';
import { answerRelated, fakeHiGitHub, fakeIntroWriting, fakeProjectPages, fakeStars } from './fakeGitHub';
import { fakePrompts } from './fakePrompts';
import { fakeAssistant } from './fakeAssistant';
import { fakeAutoTranslate, fakeTranslate } from './fakeTranslate';
import { TRANSCRIPT_TRANSLATE_PATH, TRANSLATE_PATH } from '../translateProtocol';
import { fakeDirections } from './fakeDirections';
import { fakeExtract } from './fakeExtract';
import { answerFind } from './fakeFind';
import { answerKnowledge } from './fakeKnowledge';
import { failWriting, rewriteParagraphs } from './fakeKnowledgeChange';
import { fakeBiliPlayer, fakeLiveAddress, fakePageAddress, fakePageImage, loadScript } from './checkFiles';
import { fakeLocal } from './fakeLocal';
import { paceControls } from './pace';
import type { FakeShellControls } from './fakeControls';

export type { FakeShellControls };

const DATA = '../新原型/数据-收藏.js';
/** 自己拖进来的视频和文件的样例（接在收藏那一份后面读，它往同一份里加） */
const FILES = '../新原型/数据-文件.js';
/** 浏览器插件的固定文件夹、没装 Chrome 时外框回的（插件跟着himind走第 01 张；和 app/Tests/Samples/WindowMessages.json 的 pluginFolder、chromeMissing 一样） */
const PLUGIN_FOLDER = '/Users/someone/Library/Application Support/himind/浏览器插件';
const CHROME_MISSING = { status: 409, body: { error: '没有找到 Google Chrome。himind 的浏览器插件装在 Chrome 里，请先安装 Chrome 和插件，再在 Chrome 里打开' } };

/** 和后台一样能撤的：标记（自动标读的 quiet 不算）、新建删除分类、放进移出分类、放进废纸篓和放回；改名、排顺序、彻底删除不能撤 */
function undoable(path: string, body: string | undefined): boolean {
  if (path === MARK_PATH) {
    try {
      return (JSON.parse(body ?? '{}') as { quiet?: unknown }).quiet !== true;
    } catch {
      return false;
    }
  }
  return [CATEGORIES_PATH, REMOVE_PATH, SHELVE_PATH, FILE_PATH, TRASH_PATH, ARCHIVE_PATH].includes(path);
}
/** ?agent=late 时后台晚多久起来 */
const AGENT_LATE = 700;
const MANY_AUTHORS = '../新原型/数据-生成.js';

export function fakeTransport(): Transport {
  let receive: (raw: unknown) => void = () => {};
  // 外框的回话总是晚一拍到（真外框经 WebKit 转一手），假外框也不当场回
  const deliver = (message: unknown) => setTimeout(() => receive(message), controls.wait);
  let held: unknown[] | null = null;
  /** ?images=later 时：图下好以后的样子，finishImages 时换上 */
  let waiting: WireItem[] = [];
  // 「视频转写」选了本机模型时，设好没有看本地语音识别下好、开着没有（models 在下面才有，问的时候才读）
  const settings = fakeSettings(() => models.controls.models.asr);
  const ai = fakeAI((feature) => deliver(feature === 'dailyCheck' ? { type: 'assistant' } : { type: 'prompts', ids: [] }));
  const phone = fakePhone(), telegram = fakeTelegram(), stars = fakeStars(), higithub = fakeHiGitHub(), intros = fakeIntroWriting(() => controls, deliver);
  // 整理备份那边动了：详情里「从备份恢复」跟着换（detailBackups 在下面才有，动的时候才读）
  const backup = fakeBackup({ touched: (folders) => detailBackups.touched(folders) });
  const { covers, tags, home, rework, shown } = fakeProjectPages(() => controls, deliver, () => undos);
  const picks = { folder: backup.pick, 'tweet-database': settings.pickDatabase, 'higithub-export': higithub.pick, 'cover-image': covers.pick };
  let extras = new Map<number, PrototypeExtras>();
  let authors: Record<string, PrototypeAuthor> = {};
  const custom = new Map<number, unknown>(), undos = createUndoLog();
  // 作者的名单：推文的、公众号的、Reddit 的、小红书的、Instagram 的（新原型各放一份）
  const people = fakeAuthors(() => {
    const data = window.HMC as Partial<Record<'authors' | 'wechatAccounts' | 'redditUsers' | 'xhsAuthors' | 'insAuthors', Record<string, PrototypeProfile>>> | undefined;
    return { ...data?.wechatAccounts, ...data?.redditUsers, ...data?.xhsAuthors, ...data?.insAuthors, ...data?.authors };
  });
  const notes = fakeNotes(), shelf = fakeCategoryShelf(), prompts = fakePrompts(() => controls, deliver, (custom) => undos.recordCustom(custom));
  const media = fakeMedia();
  // 统计页「AI 处理」：检查摆的数，语义搜索照假的本地模型下好、开着没有（controls 下面才有，要统计时才读）
  const semanticOn = () => models.controls.models.semantic.state === 'ready' && models.controls.models.semantic.on;
  const statsMade = () => ({ ai: { counts: controls.statsAI, semanticOn: semanticOn() }, knowledge: controls.statsKnowledge, service: controls.statsService });
  const changed = (ids: number[]) => controls.online && deliver({ type: 'changed', ids });
  const transcribe = () => settings.controls.transcribe;
  const videos = fakeVideo(custom, changed, { online: () => controls.online, missing: () => transcribeMissing(transcribe(), models.controls.models.asr), tidy: () => transcribe().tidy,
    model: (use) => ai.controls.models.find((one) => one.id === ai.controls.uses[use])?.name ?? null,
    speech: () => (transcribe().engine === 'local' ? FAKE_LOCAL_SPEECH : transcribe().model || null),
    media: (id) => media.get(id),
    source: (id) => controls.items.find((one) => one.id === id)?.source,
    note: (id) => (notes.get(id) as unknown as Record<string, unknown> | undefined) ?? null,
    // 转的时候就地改它的 transcript（和别的来源一样），再问这一篇存下了什么就带着
    article: (id) => (controls.articles.get(id)?.videos as unknown as Record<string, unknown>[] | undefined) ?? [] });
  // 公众号原版里的视频（第 23 张）：放的时候说叫什么、下没下，单独下载那边认这个文件；两边互相要，用到时才找对方
  const wechatVideos = fakeWechatVideo((id, file) => mediaFiles.oneState(id, file));
  const setItems = (items: WireItem[]) => void (controls.items = items);
  const kbChanged = (ids: string[] = []) => void (controls.online && deliver({ type: 'kb', ids }));
  const extract = fakeExtract({ items: () => controls.items, push: kbChanged, unread: (keys) => directions.study.unread(keys) });
  const directions = fakeDirections(kbChanged);
  const detailBackups = fakeDetailBackup({ items: () => controls.items, setItems, custom, tidy: () => backup.controls.tidy, changed });
  const mediaFiles = fakeMediaFiles(
    {
      items: () => controls.items,
      changed,
      recordUndo: (custom) => undos.recordCustom(custom),
      detail: (id) => notes.get(id) ?? media.get(id) ?? detailOf(id),
    },
    (id, file) => wechatVideos.controls.file === file && wechatVideos.controls.asked.some((one) => one.id === id),
  );
  const filing = fakeFiling({ items: () => controls.items, changed, recordUndo: (custom) => undos.recordCustom(custom) });
  const models = fakeLocal(), comments = fakeComments(), translating = fakeAutoTranslate(() => ai.translator());
  const translations = fakeTranslate({ items: () => controls.items, setItems, model: () => ai.translator(), changed });
  const { assistant, reports, edits } = fakeAssistant({ items: () => controls.items, categories: () => controls.categories, prompted: () => prompts.controls,
    kb: kbChanged, uses: () => ai.controls.uses, daily: () => settings.controls.automatic.check, moved: () => deliver({ type: 'assistant' }),
    put: (next, ids) => void (Object.assign(controls, next), next.categories && deliver({ type: 'categories' }), ids.length && changed(ids)) });
  const saves = fakeSaves((folder) => settings.controls.exports.placed.includes(folder));
  // 一条的详情（删过的评论拿掉），和回给窗口的一样
  const detailOf = (id: number) => {
    const found = answerDetail(controls.items, extras, authors, custom, DETAIL_PATH, new URLSearchParams({ id: String(id) }));
    return found?.status === 200 ? comments.prune(found.body) : null;
  };

  const controls: FakeShellControls = {
    loaded: false,
    problem: null,
    sent: [],
    deletedComments: comments.deleted,
    saves: saves.state,
    revealed: [],
    items: [],
    categories: [],
    online: true,
    chromeMissing: false,
    wait: 0,
    pace: paceControls,
    approval: false,
    setOnline(online, how) {
      controls.online = online;
      controls.approval = !online && how === 'approval';
      // 和真外框一样：又连上时只说「后台在」，不另说有新东西（网页自己全部重取）；要允许时多带 approval，正在重启时多带 restarting
      if (controls.approval) deliver({ type: 'agent', online, approval: true });
      else if (!online && how === 'restarting') deliver({ type: 'agent', online, restarting: true });
      else deliver({ type: 'agent', online });
    },
    setActive(active) {
      deliver({ type: 'active', active });
    },
    command(name) {
      deliver({ type: 'command', name });
    },
    show(source, item) {
      deliver({ type: 'show', source, item });
    },
    localFiles(message) {
      deliver(message);
    },
    categoriesOutside(next) {
      controls.categories = next(controls.categories);
      if (controls.online) deliver({ type: 'categories' });
    },
    mark(ids, change) {
      controls.items = controls.items.map((item) => (ids.includes(item.id) ? { ...item, ...change } : item));
      if (controls.online) deliver({ type: 'changed', ids });
    },
    pause() {
      held ??= [];
    },
    resume() {
      const queued = held ?? [];
      held = null;
      queued.forEach(deliver);
    },
    settings: settings.controls,
    ai: ai.controls,
    translate: translations.controls, autoTranslate: translating.controls, assistant: assistant.controls, reports: reports.controls, edits: edits.controls,
    video: videos.controls,
    wechatVideo: wechatVideos.controls,
    mediaFiles: mediaFiles.controls,
    phone: phone.controls,
    filing: filing.controls,
    telegram: telegram.controls,
    stars: stars.controls, higithub: higithub.controls, intros: intros.controls, prompts: prompts.controls, ...shown,
    backup: backup.controls,
    local: models.controls, kbChanged,
    extract: extract.controls, study: directions.study,
    rewriteTopic: () => {
      const was = rewriteParagraphs();
      deliver({ type: 'kb', ids: [] });
      return was;
    },
    failTopic: (why) => void (failWriting(why), deliver({ type: 'kb', ids: [] })),
    articles: new Map(),
    statsAI: fakeStatsAI(),
    statsKnowledge: fakeStatsKnowledge(),
    statsService: fakeStatsService(),
    add({ authorHandle, lead, wire }) {
      const id = Math.max(0, ...controls.items.map((item) => item.id)) + 1;
      const now = new Date().toISOString();
      controls.items.unshift({ id, source: 'x', url: `https://x.com/${authorHandle}/status/${id}`, author_id: authorHandle, author_handle: authorHandle, author_name: authorHandle, avatar: null, lead, media: [], stats: null, saved_at: now, published_at: now, ...wire });
      if (controls.online) deliver({ type: 'changed', ids: [id] });
      return id;
    },
    finishImages() {
      const changed = waiting.filter((item) => controls.items.some((now) => now.id === item.id));
      controls.items = controls.items.map((item) => waiting.find((done) => done.id === item.id) ?? item);
      waiting = [];
      if (changed.length > 0 && controls.online) deliver({ type: 'changed', ids: changed.map((item) => item.id) });
      return changed.length;
    },
    picture,
    setDetail(id, wire) {
      custom.set(id, wire);
      if (controls.online) deliver({ type: 'changed', ids: [id] });
    },
    detailBackup: (id, files) => detailBackups.put(id, files),
    patchNote(id, patch) {
      notes.patch(id, patch);
      if (controls.online) deliver({ type: 'changed', ids: [id] });
    },
    putNote: (note) => notes.put(note),
    putMedia: (detail) => (media.put(detail), putYouTube(controls.items, detail, custom)),
    refresh(id, lead) {
      controls.items = controls.items.map((item) => (item.id === id ? { ...item, lead } : item));
      if (controls.online) deliver({ type: 'changed', ids: [id] });
    },
    complete(id, wire) {
      controls.items = controls.items.map((item) => (item.id === id ? { ...item, ...wire, needs_completion: false } : item));
      if (controls.online) deliver({ type: 'changed', ids: [id] });
    },
  };
  window.__fakeShell = controls;

  const params = new URLSearchParams(location.search);
  const empty = params.has('empty');
  const many = Number(params.get('many')) || 0;
  if (params.has('paused')) held = [];
  const all = params.get('sources') === 'all';
  const loading = loadPrototype(params.get('authors') === 'many', all).then(
    (items) => {
      ({ extras, authors } = prototypeExtras(window.HMC));
      if (!empty) controls.categories = prototypeCategories(window.HMC);
      controls.items = empty ? [] : many > 0 ? manyItems(items, many) : items;
      if (all && !empty) {
        const articles = prototypeArticles(window.HMC);
        const cards = prototypeNotes(window.HMC);
        const videos = prototypeMedia(window.HMC);
        articles.pages.forEach((page, id) => controls.articles.set(id, page));
        articles.reddit.forEach((wire, id) => custom.set(id, wire));
        videos.posts.forEach((wire, id) => custom.set(id, wire));
        notes.set(cards.notes);
        media.set(videos.details);
        const photos = fakeImages(Number(params.get('photos') ?? 0));
        photos.notes.forEach((one) => notes.put(one));
        const projects = fakeProjects(Number(params.get('projects') ?? 0));
        projects.forEach((one, n) => putProjectPage(one, n, PROJECT_KINDS, controls.articles, custom));
        const more = [...[articles, cards, videos, photos].flatMap((one) => one.items), ...projects];
        controls.items = [...controls.items, ...more].sort((a, b) => b.saved_at.localeCompare(a.saved_at));
        if (photos.items.length) controls.categories = withImageCategories(controls.categories);
        if (projects.length) controls.categories = withProjectCategories(controls.categories);
      }
      if (params.get('images') === 'later') {
        waiting = controls.items.filter((item) => item.avatar || item.media?.length);
        controls.items = controls.items.map((item) => ({ ...item, avatar: null, media: item.media?.map((one) => ({ ...one, thumb: null })) }));
      }
      controls.loaded = true;
    },
    (error: unknown) => {
      controls.problem = String(error);
    },
  );

  function answer(message: Outgoing) {
    if (message.type === 'ready') {
      deliver({ type: 'active', active: true });
      // 和装好的正式版一样：等后台起来的那会儿不说「断了」，起来了直接说「在」
      if (params.get('agent') === 'late') {
        controls.online = false;
        setTimeout(() => controls.setOnline(true), AGENT_LATE);
        return;
      }
      deliver(controls.approval ? { type: 'agent', online: false, approval: true } : { type: 'agent', online: controls.online });
      return;
    }
    // 选文件夹、选旧推文数据库、导出放哪是外框自己的事（弹面板），后台没开也行
    if (message.type === 'pick') return deliver({ type: 'response', id: message.id, ...picks[message.what]() });
    if (message.type === 'place') return deliver({ type: 'response', id: message.id, ...settings.place(message) });
    // 让 Chrome 打开扩展程序页（插件跟着himind走第 01 张）：外框自己的事，后台没开也行；不真的开，检查看 sent
    if (message.type === 'chrome') {
      return deliver({ type: 'response', id: message.id, ...(controls.chromeMissing ? CHROME_MISSING : { status: 200, body: {} }) });
    }
    if (message.type === 'reveal' || message.type === 'save') {
      const reply = ({ status, body }: { status: number; body: unknown }) => deliver({ type: 'response', id: message.id, status, body });
      // 和真外框一样：在访达里显示刚存的图是外框自己的事，后台没开也行；存图片要从后台拿原图
      if (message.type === 'reveal' && (message.what === 'saved' || message.what === 'exported')) return reply(message.what === 'saved' ? saves.reveal(message.path) : settings.revealExported(message.path));
      if (message.type === 'reveal' && message.what === 'plugin') return reply({ status: 200, body: { path: PLUGIN_FOLDER } });
      // 用默认程序打开原件：假外框不开任何东西，检查看 sent
      if (message.type === 'reveal' && message.what === 'original') return reply({ status: 200, body: { path: '/假的原文件' } });
      if (!controls.online) return reply({ status: 0, body: { error: '无法连接后台' } });
      if (message.type === 'reveal' && message.what === 'prompt') return reply(prompts.place(message.item));
      if (message.type === 'reveal' && message.what === 'report') return reply(reports.place(message.item));
      if (message.type === 'reveal' && message.what === 'item') return reply(revealFile(controls.items, message.item, controls.revealed));
      if (message.type === 'save') return held ? void held.push({ type: 'response', id: message.id, ...saves.save(message) }) : reply(saves.save(message)); // pause 时存图的回话也先扣着（看「正在下载原图」）
      void settings.reveal().then(reply);
      return;
    }
    // 红绿灯、按钮区、菜单、打开链接、放进剪贴板是外框自己的事，不回话（检查看 sent 里发过什么）
    if (message.type !== 'request') return;
    const reply = (status: number, body: unknown) => {
      const response = { type: 'response', id: message.id, status, body };
      if (held) held.push(response);
      else deliver(response);
    };
    // 后台断着：在这里就挡住，下面那些假接口一样都不碰。先照做了再说连不上，断着时点的停止、开始就悄悄生效了
    if (!controls.online) return reply(0, { error: '无法连接后台' });
    const url = new URL(message.path, 'http://fake-shell');
    if (url.pathname === LOCAL_KINDS_PATH) return reply(200, fakeKindsReply());
    const local = message.path.startsWith('/');
    const setting = local ? settings.answer(message.method, url.pathname, message.body) : null;
    const filed = local && !setting ? shelf.answer(controls.items, controls.categories, message.method, url.pathname, message.body) : null;
    const binned = local && !setting ? answerTrash(controls.items, message.method, url.pathname, message.body) : null;
    const marked = local && !setting ? (answerMarks(controls.items, controls.categories, message.method, url.pathname, message.body) ?? filed ?? binned) : null;
    if (local && !setting && !marked && url.pathname === DELETE_COMMENTS_PATH) {
      const removed = comments.answer(message.method, url.pathname, message.body, detailOf)!;
      // 和后台一样：删好了先回话，再说这一条变了
      reply(removed.status, removed.body);
      if (removed.changed?.length) deliver({ type: 'changed', ids: removed.changed });
      return;
    }
    if (local && !setting && !marked && (url.pathname === TRANSLATE_PATH || url.pathname === TRANSCRIPT_TRANSLATE_PATH)) {
      // 和后台一样：存好了先回话，再说这一条变了（视频的文字稿也一样，待定第 29 张）
      const asked = url.pathname === TRANSLATE_PATH ? translations.answer(message.method, url.pathname, message.body, detailOf)! : videos.translate(message.body);
      void asked.then((done) => {
        reply(done.status, done.body);
        if (done.changed?.length && controls.online) deliver({ type: 'changed', ids: done.changed });
      });
      return;
    }
    if (marked) {
      // 和后台一样：标成了先回话（能撤的带撤销编号），再说这几条变了
      const before = { items: controls.items, categories: controls.categories };
      if (marked.items) controls.items = marked.items;
      // 名单变了：后台另说一句，和回话谁先到不一定
      if (filed?.categories) {
        controls.categories = filed.categories;
        deliver({ type: 'categories' });
      }
      let body = marked.body;
      if (marked.status === 200 && undoable(url.pathname, message.body)) {
        const undo = undos.record(before, { items: controls.items, categories: controls.categories }, marked.changed ?? []);
        if (undo !== null) body = { ...(body as object), undo };
      }
      if (binned?.purged?.length) undos.forget(binned.purged);
      reply(marked.status, body);
      if (marked.changed?.length) deliver({ type: 'changed', ids: marked.changed });
      return;
    }
    if (local && !setting && url.pathname === UNDO_PATH) {
      let id: unknown;
      try {
        id = (JSON.parse(message.body ?? '') as { undo?: unknown }).undo;
      } catch {
        id = null;
      }
      if (message.method !== 'POST' || !Number.isInteger(id) || (id as number) <= 0) return reply(400, { error: 'undo 要撤销编号' });
      const undone = undos.undo(id as number, { items: controls.items, categories: controls.categories });
      if (undone.state) ({ items: controls.items, categories: controls.categories } = undone.state);
      if (undone.state) deliver({ type: 'categories' });
      reply(undone.status, undone.body);
      if (undone.changed?.length) deliver({ type: 'changed', ids: undone.changed });
      return;
    }
    // 手机收集（第 25 张工单：收件箱；第 26 张：Telegram 机器人）
    const asked = [message.method, url.pathname, message.body] as const;
    const phoned = local && !setting ? (phone.answer(...asked) ?? filing.answer(...asked)) : null;
    if (phoned) return reply(phoned.status, phoned.body);
    // Telegram 机器人（第 26 张）、GitHub 星标、备份（第 27 张起）、AI 模型（第 22 张工单）
    const asks = { paths: ai.paths, answer: ai.answer };
    const services = [telegram, stars, higithub, intros, prompts, covers, home, tags, rework, backup, translating, assistant, reports, edits, asks];
    const service = !local || setting ? null : services.find((one) => one.paths.includes(url.pathname));
    if (service) {
      // 整理备份要看 ?kind=（列哪一类）、GitHub 首页要看 ?ids=、整理提示词、助手要看 ?id=，别的不看
      const answered = service === backup || service === home || service === prompts || service === assistant || service === reports || service === edits
        ? service.answer(message.method, url.pathname, message.body, url.searchParams)
        : service.answer(message.method, url.pathname, message.body);
      return void answered!.then(({ status, body }) => reply(status, body));
    }
    // 知识库、拆解，和本地模型（语义搜索、本地语音识别两行）
    const own = () =>
      answerRelated(url, controls.items) ?? directions.answer(message.method, url.pathname, url.searchParams, message.body) ??
      extract.answer(message.method, url.pathname, url.searchParams, message.body) ??
      answerFind(message.method, url.pathname, url.searchParams) ??
      answerKnowledge(message.method, url.pathname, url.searchParams, controls.items, message.body, kbChanged) ??
      models.answer(message.method, url.pathname, message.body, url.searchParams, controls.items);
    const after = local && !setting ? own() : null;
    if (after) {
      void Promise.resolve(after).then(({ status, body }) => reply(status, body));
      return;
    }
    // 公众号原版里的视频（公众号这条线第 20 张）
    const played = local && !setting ? wechatVideos.answer(message.method, url.pathname, message.body) : null;
    if (played) {
      void played.then(({ status, body }) => reply(status, body));
      return;
    }
    const answer =
      local && !setting
        ? (answerList(controls.items, url.pathname, url.searchParams, controls.categories) ??
          detailBackups.dress(mediaFiles.dress(answerDetail(controls.items, extras, authors, custom, url.pathname, url.searchParams))) ??
          videos.answer(message.method, url.pathname, message.body) ??
          mediaFiles.answer(message.method, url.pathname, message.body) ??
          answerPaths(controls.items, url.pathname, url.searchParams) ??
          detailBackups.dressArticle(covers.dress(answerArticle(controls.articles, controls.items, url.pathname, url.searchParams), url), url.searchParams) ??
          detailBackups.dress(mediaFiles.dress(notes.answer(message.method, url.pathname, url.searchParams))) ??
          detailBackups.dress(mediaFiles.dress(media.answer(message.method, url.pathname, url.searchParams))) ??
          answerStats(controls.items, controls.categories, people.list, statsMade(), message.method, url.pathname) ??
          // 作者那几条只数不在废纸篓里的（和后台一样）
          people.answer(controls.items.filter((item) => !item.trashed), message.method, url.pathname, url.searchParams, message.body))
        : null;
    if (!answer && !setting) return reply(403, { error: `外框不转这条路：${message.path}` });
    if (setting) {
      // 要的时候还连着、没等回话就断了
      void setting.then(({ status, body }) => (controls.online ? reply(status, body) : reply(0, { error: '无法连接后台' })));
      return;
    }
    if (controls.problem) return reply(500, { error: controls.problem });
    const detailed = (body: unknown) => translations.apply(Number(url.searchParams.get('id')), comments.prune(body));
    if (answer) reply(answer.status, answer.status === 200 && url.pathname === DETAIL_PATH ? detailed(answer.body) : answer.body);
  }

  return {
    preview: !params.has('live'),
    pageAddress: (id) => fakePageAddress(id, controls.items.some((one) => one.id === id && one.source === 'web')),
    liveAddress: fakeLiveAddress, playerAddress: fakeBiliPlayer,
    wechatVideoAddress: (id, video) => wechatVideos.address(id, video),
    pageImage: fakePageImage,
    takeFiles: fakeImport({ controls, media, putNote: (note) => notes.put(note), deliver }),
    post(message) {
      controls.sent.push(message);
      void loading.then(() => answer(message));
    },
    listen(handler) {
      receive = handler;
    },
  };
}

/** many：再读编出来的一千多位作者（接在收藏那一份后面读，它往同一份里加） */
async function loadPrototype(many: boolean, files: boolean): Promise<WireItem[]> {
  await loadScript(DATA);
  if (files) await loadScript(FILES);
  if (many) {
    window.HM ??= { num: (n) => n };
    await loadScript(MANY_AUTHORS);
  }
  // 平台编号：知识库认收藏用「来源/编号」，假数据里拿行号当编号
  return prototypeItems(window.HMC).map((item) => ({ source_id: String(item.id), ...item }));
}
