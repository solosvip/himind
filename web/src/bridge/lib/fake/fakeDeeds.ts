// 假外框里助手替他点的几样（助手第 13、14 张，照后台 Assistant+Deeds.swift 的样子回），照说的话里有没有这几个字：
// 「清空」备一样等他点「执行」，点了 X 的废纸篓真的空；「米灰」换纸，当场做好、能撤；「断开」做不成；「打开」「去」带他去（见 PLACES），开着一条说「浏览器」「访达」。
// 检查要别的样子，写 __fakeShell.assistant.outcome 的 deeds。
import type { AssistantPlace } from '../assistantProtocol';
import type { DeedChoice } from '../assistantDeeds';
import type { FakeEditsAround } from './fakeEdits';
import type { FakeSettingsControls } from './fakeSettings';
import { later } from './pace';

export interface WireDeed {
  id: number;
  title: string;
  detail?: string;
  state: 'waiting' | 'doing' | 'done' | 'failed' | 'declined' | 'undone';
  problem?: string;
  undoable?: boolean;
  going?: object;
}

export interface FakeDeedsAround extends Pick<FakeEditsAround, 'items' | 'put'> {
  settings(): FakeSettingsControls;
  moved(): void;
}

const PLACES: [string, string, object][] = [
  ['备份', '设置 › 备份', { page: ['设置', '备份'] }], ['外观', '设置 › 外观', { page: ['设置', '外观'] }],
  ['星', 'X › 星标', { page: ['x'], filter: 'starred' }], ['知识', '知识库', { page: ['知识库'] }],
  ['视频提示词', '提示词 › 视频', { page: ['提示词'], kind: 'video' }],
];

export function fakeDeeds({ items, put, settings, moved }: FakeDeedsAround) {
  let nextId = 1;
  /** 执行、撤销各做什么；没有的只换个写法 */
  const works = new Map<number, { run?: () => void; undo?: () => void }>();
  const made = (one: Omit<WireDeed, 'id'>, work: { run?: () => void; undo?: () => void } = {}): WireDeed => {
    const id = nextId++;
    works.set(id, work);
    return { ...one, id };
  };
  const binned = () => items().filter((one) => one.source === 'x' && one.trashed);

  /** 这句话替他点了哪几样、答什么；不归这里管的回 null */
  function make(said: string, place: AssistantPlace): { answer: string; what: string; deeds(): WireDeed[] } | null {
    if (said.includes('清空')) {
      const run = () => {
        const gone = new Set(binned().map((one) => one.id));
        put({ items: items().filter((one) => !gone.has(one.id)) }, [...gone]);
      };
      const deeds = () => [made({ title: '清空废纸篓：X', detail: '彻底删除后找不回来', state: 'waiting' }, { run })];
      return { answer: `X 的废纸篓里有 ${binned().length} 条，备好了，点「执行」就清空。`, what: '清空废纸篓', deeds };
    }
    if (said.includes('米灰')) {
      const deeds = () => {
        const { paper } = settings();
        settings().paper = 'mi';
        return [made({ title: '改外观：米灰', state: 'done', undoable: true }, { undo: () => void (settings().paper = paper) })];
      };
      return { answer: '窗口已换成米灰的纸。', what: '改外观', deeds };
    }
    if (said.includes('断开')) {
      const deeds = () => [made({ title: '断开 Telegram', state: 'failed', problem: '无法连接 Telegram，请检查网络' })];
      return { answer: '没有断开成，原因写在下面。', what: '断开 Telegram', deeds };
    }
    const how = said.includes('浏览器') ? 'browser' : said.includes('访达') ? 'finder' : null, one = items().find((item) => item.id === place.item);
    if (how && one) {
      const ref = { key: `${one.source}/${one.source_id ?? one.id}`, kind: 'item', title: one.lead.slice(0, 24), id: one.id, source: one.source };
      const deeds = () => [made({ title: `${how === 'browser' ? '在浏览器中打开' : '在访达中显示'}《${ref.title}》`, state: 'done', going: { how, ref } })];
      return { answer: '好了。', what: ref.title, deeds };
    }
    const to = /打开|去/.test(said) && PLACES.find(([word]) => said.includes(word));
    if (!to) return null;
    return { answer: `已打开${to[1]}。`, what: to[1], deeds: () => [made({ title: to[1], state: 'done', going: { how: 'here', ...to[2] } })] };
  }

  /** 点了一下：马上回，做的过一步才好（pace 的「assistant」）。点过的、撤不了的回后台那句话 */
  function pick(deed: WireDeed, choice: DeedChoice): string | null {
    const { run, undo } = works.get(deed.id) ?? {};
    if (choice === 'stop') {
      if (deed.state === 'doing') Object.assign(deed, { state: 'failed', problem: '已停止' });
      return null;
    }
    if (choice === 'undo') {
      if (!deed.undoable) return '这项操作无法撤销';
      undo?.();
      Object.assign(deed, { state: 'undone', undoable: undefined });
      return null;
    }
    if (deed.state !== 'waiting') return '这项操作已处理过';
    deed.state = choice === 'cancel' ? 'declined' : 'doing';
    if (choice === 'run') {
      later('assistant', () => {
        if (deed.state !== 'doing') return;
        run?.();
        deed.state = 'done';
        moved();
      });
    }
    return null;
  }
  return { make, pick };
}
