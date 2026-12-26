// 设置页那几条怎么发（后台的 SettingsAPI，第 21 张工单，settingsProtocol.ts；本地模型、本地处理是第 34 张，localProtocol.ts）。
// shell.ts 把它要的几样（要一回、改一回；发一条要回话的消息、把回话读成结果——在访达里显示、让 Chrome 打开是外框自己的事，不经后台）交过来。
import { LOCAL_MODEL_PATH, LOCAL_PATH, LOCAL_PROCESS_PATH, LOCAL_QUEUE_PATH, parseLocal, parseProcessed, type Local, type LocalProcessed, type ModelAction, type ModelKey, type QueueChange } from './localProtocol';
import {
  DOWNLOADS_PATH,
  LIBRARY_PATH,
  parseDownloads,
  parseLibrary,
  parsePlugin,
  parseSettings,
  parseStorage,
  PLUGIN_PATH,
  RETRY_PATH,
  SETTINGS_PATH,
  settingsChangeBody,
  STORAGE_PATH,
  type Downloads,
  type PluginStatus,
  type Settings,
  type SettingsChange,
  type Storage,
} from './settingsProtocol';
import { EXTENSIONS_PAGE, type Outgoing } from './protocol';
import type { Result } from './shell';
import {
  parseProgramKey,
  parseSharing,
  SHARING_CHANGE_PATH,
  SHARING_KEY_PATH,
  SHARING_PATH,
  type ProgramKey,
  type Sharing,
  type SharingChange,
} from './sharingProtocol';
import { parseReading, parseReadingGuide, READING_CHANGE_PATH, READING_GUIDE_PATH, READING_PATH, type Reading, type ReadingChange } from './readingProtocol';

/** 设置页用的（后台的 SettingsAPI）；改了的回改好以后的样子，没改成的 ok 是 false、message 说为什么 */
export interface SettingsApi {
  read(): Promise<Result<Settings>>;
  /** 改几项（不改的不写），马上存进后台（没有「保存」按钮） */
  change(change: SettingsChange): Promise<Result<Settings>>;
  library(): Promise<Result<{ path: string }>>;
  /** 资料库各部分占多少硬盘（大的资料库要数一会儿） */
  storage(): Promise<Result<Storage>>;
  /** 「重新计算」（统计页第 04 张）：不管上回多久前数的都重数，回的和 storage 一样（数得快的已经是新的，不然写着正在重数） */
  recountStorage(): Promise<Result<Storage>>;
  downloads(): Promise<Result<Downloads>>;
  /** 没下成的都再试一次：不等下完就回 */
  retryDownloads(): Promise<Result<Downloads>>;
  plugin(): Promise<Result<PluginStatus>>;
  /** 在访达里显示资料库文件夹 */
  revealLibrary(): Promise<Result<{ path: string }>>;
  /** 在访达里选中浏览器插件的固定文件夹（插件跟着himind走第 01 张；外框先放好，后台没开也行）：回 {path} */
  revealPlugin(): Promise<Result<{ path: string }>>;
  /** 让 Chrome 打开扩展程序页：打开了是 ok，没装 Chrome 是没照办、原因在 message */
  openExtensionsPage(): Promise<Result<true>>;
  /** 本地模型、本地处理（第 34 张工单，localProtocol.ts；后台从搜索第 04 张起回语义搜索，第 06 张起回处理队列） */
  local(): Promise<Result<Local>>;
  model(key: ModelKey, action: ModelAction): Promise<Result<Local>>;
  queue(change: QueueChange): Promise<Result<Local>>;
  /** 这几条现在就处理（插到最前）：回排上了几条；没打开语义搜索时不行 */
  process(ids: readonly number[]): Promise<Result<LocalProcessed>>;
  /** 给本机其他程序用（本地模型共享第 03 张，sharingProtocol.ts）：开没开、地址、哪些程序；改一样回改好的；再要一回某个程序的密钥 */
  sharing(): Promise<Result<Sharing>>;
  changeSharing(change: SharingChange): Promise<Result<Sharing>>;
  programKey(id: string): Promise<Result<ProgramKey>>;
  /** 给其他 AI 看收藏和知识库（知识库第 07 张，readingProtocol.ts）：允许看、允许存没有（一回改一样）；复制给 AI 的接入说明 */
  reading(): Promise<Result<Reading>>;
  changeReading(change: ReadingChange): Promise<Result<Reading>>;
  readingGuide(): Promise<Result<string>>;
}

type Reply = { status: number; body: unknown };

export interface SettingsWire {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  ask(message: (id: number) => Outgoing): Promise<Reply>;
  /** 叫外框用 Chrome 打开一个地址，没装 Chrome 回原因 */
  openInChrome(url: string): Promise<Result<true>>;
  read<T>(path: string, reply: Reply, parse: (body: unknown) => T | null, what: string): Result<T>;
}

export function settingsApi({ get, send, ask, read, openInChrome }: SettingsWire): SettingsApi {
  return {
    read: () => get(SETTINGS_PATH, [], parseSettings, '设置'),
    change: (change) => send('PUT', SETTINGS_PATH, settingsChangeBody(change), parseSettings, '设置'),
    library: () => get(LIBRARY_PATH, [], parseLibrary, '资料库位置'),
    storage: () => get(STORAGE_PATH, [], parseStorage, '空间占用'),
    recountStorage: () => send('POST', STORAGE_PATH, {}, parseStorage, '空间占用'),
    downloads: () => get(DOWNLOADS_PATH, [], parseDownloads, '下载情况'),
    retryDownloads: () => send('POST', RETRY_PATH, {}, parseDownloads, '下载情况'),
    plugin: () => get(PLUGIN_PATH, [], parsePlugin, '插件情况'),
    revealLibrary: async () => read(LIBRARY_PATH, await ask((id) => ({ type: 'reveal', id, what: 'library' })), parseLibrary, '资料库位置'),
    // 插件跟着himind走第 01 张：外框先放好插件再选中它的固定文件夹；让 Chrome 打开扩展程序页（没装 Chrome 回原因）
    revealPlugin: async () => read('reveal', await ask((id) => ({ type: 'reveal', id, what: 'plugin' })), parseLibrary, '插件文件夹'),
    openExtensionsPage: () => openInChrome(EXTENSIONS_PAGE),
    local: () => get(LOCAL_PATH, [], parseLocal, '本地模型'),
    model: (key, action) => send('POST', LOCAL_MODEL_PATH, { key, action }, parseLocal, '本地模型'),
    queue: (change) => send('POST', LOCAL_QUEUE_PATH, change, parseLocal, '本地处理'),
    process: (ids) => send('POST', LOCAL_PROCESS_PATH, { ids }, parseProcessed, '立即处理'),
    sharing: () => get(SHARING_PATH, [], parseSharing, '共享设置'),
    changeSharing: (change) => send('POST', SHARING_CHANGE_PATH, change, parseSharing, '共享设置'),
    programKey: (id) => send('POST', SHARING_KEY_PATH, { id }, parseProgramKey, '程序密钥'),
    reading: () => get(READING_PATH, [], parseReading, '收藏和知识库的设置'),
    changeReading: (change) => send('POST', READING_CHANGE_PATH, change, parseReading, '收藏和知识库的设置'),
    readingGuide: () => send('POST', READING_GUIDE_PATH, {}, parseReadingGuide, '接入说明'),
  };
}
