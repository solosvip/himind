// 假外框里给 GitHub 项目换封面、重做封面那几条（GitHub这条线第 09 张，照后台 app/Sources/Agent/GitHubCovers/ 的样子回）：都记在内存里，刷新复原。
// 能换的几张跟着项目那一页（fakeProjectPage 摆的 project.covers）；换了以后列表那一行的封面跟着变、说它变了。
// 检查经 window.__fakeShell.covers 摆布：选文件回 pick 摆的（null 是点了取消），problem 摆了就换不成、照它的原话；pace 的「covers」管换的这一步。
// 重做：没给「重做封面」选模型（uses.projectCover）照后台回 428；照模型设的同时画几张、没设是 4（pace 的「redraws」管画好这一步），drawProblem 摆了就画不成。
import {
  COVERS_ADD_PATH, COVERS_BATCH_PATH, COVERS_CANCEL_PATH,
  COVERS_DISMISS_PATH, COVERS_DRAW_PATH, COVERS_PATHS, COVERS_PROMPT_PATH, COVERS_REDRAWS_PATH, type ProjectCoverChoice,
} from '../coversProtocol';
import type { WireItem } from '../protocol';
import type { FakeAIControls } from './fakeAI';
import type { FakeArticles } from './fakeArticle';
import type { FakeReply } from './fakePages';
import { later } from './pace';
import { picture } from './pictures';

/** 正在重做的、没画成的：since 是发出去的时间，还没发的没有 */
interface FakeRedraw {
  since?: string;
  problem?: string;
  /** 没等到、任务号还留着的：再点是接着取，不重新下单 */
  kept?: true;
}

export interface FakeCoversControls {
  pick: string | null;
  problem: string | null;
  drawProblem: string | null;
  /** 没画成的是没等到（任务号还留着） */
  drawKept: boolean;
  redraws: Map<number, FakeRedraw>;
  /** 一共下了几单（要花钱的） */
  orders: number;
  /** 自己改过的提示词；null 是没改过 */
  prompt: string | null;
}

/** 要用假外框里的：列表的几条、每个项目点开是什么样、选了哪个模型 */
type Around = () => { items: WireItem[]; articles: FakeArticles; ai: Pick<FakeAIControls, 'uses' | 'models'> };

const NO_MODEL = '未选择图片生成模型，请在设置的「AI 功能」中为「重做封面」选择';
const STANDARD = `生成这个 GitHub 开源项目的封面图，比例2:1。\n项目名称：{项目名}\n项目介绍：{项目介绍}\n
这张图是这个项目在 GitHub 上的封面，要让刷到它的开发者一眼认出这个项目、想点进来看。\n
1. 这是一张封面，不是宣传海报或信息图：画面围绕一个最核心的视觉展开，主次分明，留出呼吸的空间。
2. 项目名称是画面里唯一的文字，清晰、拼写正确。
3. 不要：罗列功能、数字统计、按钮、一排排图标、说明小字、GitHub 标志、「Open Source」字样。
4. 不要：机器人、AI 美女脸、发光粒子、霓虹渐变。`;

/** 后台写的样子：时间写字，没有的不写 */
export const wireCovers = (covers: readonly ProjectCoverChoice[]) =>
  covers.map(({ at, src, ...one }) => ({ ...one, ...(at ? { at: at.toISOString() } : {}), ...(src ? { src } : {}) }));

export function fakeProjectCovers(around: Around, deliver: (message: unknown) => void) {
  const controls: FakeCoversControls = {
    pick: '/Users/me/Pictures/tidepool.png', problem: null, drawProblem: null, drawKept: false, redraws: new Map(), orders: 0, prompt: null,
  };
  /** 每个项目原来的封面；画星图的是 null */
  const original = new Map<number, string | null>();
  const turns = new Map<number, number>();
  const changed = (id: number) => deliver({ type: 'changed', ids: [id] });

  const wear = (id: number, covers: ProjectCoverChoice[]) => {
    const state = around(), saved = state.articles.get(id)!, item = state.items.find((one) => one.id === id)!;
    if (!original.has(id)) original.set(id, item.media?.[0]?.thumb ?? null);
    const natural = original.get(id)!, worn = covers.find((one) => one.current)!;
    const next = covers.map((one) => (one.kind === 'original' ? { ...one, src: one.current ? null : natural } : one));
    const thumb = worn.kind === 'original' ? natural : worn.src;
    const media: WireItem['media'] = thumb ? [{ kind: 'image', width: 1280, height: 640, thumb }] : [];
    state.articles.set(id, { ...saved, project: { ...saved.project!, covers: next } });
    state.items = state.items.map((one) => (one.id === id ? { ...one, media } : one));
    changed(id);
    return next;
  };
  const covering = (id: number) => around().articles.get(id)?.project?.covers;
  /** 多放一张：自己选的、重做的 */
  const kept = (covers: ProjectCoverChoice[], id: number, kind: 'own' | 'drawn') => {
    const nth = covers.filter((one) => one.kind === kind).length, seed = id + (kind === 'own' ? 40 : 60) + nth;
    const name = `${kind}-${1_795_000_000 + nth}`;
    return { name, covers: [...covers, { name, kind, at: new Date(), current: false, src: picture(seed, 1200, 600) }] };
  };
  const worn = (covers: ProjectCoverChoice[], name: string) => covers.map((one) => ({ ...one, current: one.name === name }));

  // —— 重做
  const model = () => around().ai.models.find((one) => one.id === around().ai.uses.projectCover);
  const parallel = () => model()?.image?.parallel ?? 4;
  const redraw = (id: number) => {
    const one = controls.redraws.get(id), price = model()?.image?.price;
    const phase = one?.problem ? 'failed' : one ? (one.since ? 'drawing' : 'waiting') : model() ? 'idle' : 'unset';
    return { phase, ...one, ...(price === undefined ? {} : { price }) };
  };
  const paint = () => {
    const { redraws } = controls;
    if ([...redraws.values()].filter((one) => one.since && !one.problem).length >= parallel()) return;
    const next = [...redraws].find(([, one]) => !one.since && !one.problem);
    if (!next) return;
    const [id] = next;
    if (!next[1].kept) controls.orders += 1;
    redraws.set(id, { since: new Date().toISOString() });
    changed(id);
    later('redraws', () => {
      if (controls.drawProblem) {
        redraws.set(id, { problem: controls.drawProblem, ...(controls.drawKept ? { kept: true } : {}) });
        changed(id);
      } else {
        redraws.delete(id);
        const { name, covers } = kept(covering(id)!, id, 'drawn');
        wear(id, worn(covers, name));
      }
      paint();
    });
    paint();
  };
  /** 排上一个；已经排着、正在画的不动 */
  const ask = (id: number) => {
    const now = controls.redraws.get(id);
    if (now && !now.problem) return;
    controls.redraws.delete(id);
    controls.redraws.set(id, now?.kept ? { kept: true } : {});
    changed(id);
  };
  const quote = (ids: readonly number[]) => {
    const states = ids.filter((id) => covering(id)).map((id) => controls.redraws.get(id)), price = model()?.image?.price;
    const going = states.filter((one) => one && !one.problem).length, kept = states.filter((one) => one?.problem && one.kept).length;
    return { count: states.length - going - kept, kept, going, parallel: parallel(), ...(price === undefined ? {} : { price }) };
  };
  const entries = (failed: boolean) =>
    [...controls.redraws].filter(([, one]) => !!one.problem === failed).map(([id, { problem, since }]) => {
      const item = around().items.find((one) => one.id === id)!;
      return { id, name: `${item.author_name}/${item.lead}`, ...(problem ? { problem } : {}), ...(problem || since ? {} : { waiting: true }) };
    });
  const prompt = () => ({ status: 200, body: { text: controls.prompt ?? STANDARD, standard: controls.prompt === null } });

  async function answer(method: string, path: string, raw: string | undefined) {
    const no = (status: number, error: string) => ({ status, body: { error } });
    if (method === 'GET' && path === COVERS_REDRAWS_PATH) return { status: 200, body: { drawing: entries(false), failed: entries(true) } };
    if (method === 'GET' && path === COVERS_PROMPT_PATH) return prompt();
    if (method !== 'POST') return no(405, `${path} 不收 ${method}`);
    const { id = 0, name, text, ids = [], order } = JSON.parse(raw ?? '{}') as { id?: number; name?: string; text?: string; ids?: number[]; order?: boolean };
    if (path === COVERS_CANCEL_PATH) {
      for (const [one, state] of [...controls.redraws]) if (!state.since && !state.problem && controls.redraws.delete(one)) changed(one);
      return { status: 200, body: { drawing: entries(false), failed: entries(true) } };
    }
    if (path === COVERS_BATCH_PATH) {
      if (!model()) return no(428, NO_MODEL);
      const said = quote(ids);
      if (order) (ids.filter((one) => covering(one)).forEach(ask), paint());
      return { status: 200, body: said };
    }
    if (path === COVERS_PROMPT_PATH) {
      const lost = text === undefined ? undefined : ['{项目名}', '{项目介绍}'].find((one) => !text.includes(one));
      if (lost) return no(400, `提示词中需要保留 ${lost}`);
      controls.prompt = text === undefined || text.trim() === STANDARD ? null : text.trim();
      return prompt();
    }
    if (!covering(id)) return no(404, '找不到这个项目，可能已被删除');
    if (path === COVERS_DRAW_PATH || path === COVERS_DISMISS_PATH) {
      const now = controls.redraws.get(id);
      if (path === COVERS_DISMISS_PATH) {
        if (now?.problem) controls.redraws.delete(id);
        changed(id);
      } else if (!model()) return no(428, NO_MODEL);
      else (ask(id), paint());
      return { status: 200, body: redraw(id) };
    }
    const turn = (turns.get(id) ?? 0) + 1;
    turns.set(id, turn);
    await new Promise<void>((done) => later('covers', done));
    if (controls.problem) return no(502, controls.problem);
    let covers = covering(id)!, to = name ?? '';
    if (path === COVERS_ADD_PATH) ({ name: to, covers } = kept(covers, id, 'own'));
    if (!covers.some((one) => one.name === to)) return no(404, '找不到这张封面，可能已被删除');
    // 接连点了几张的只换最后点的那张
    const latest = turns.get(id) === turn ? wear(id, worn(covers, to)) : covers;
    return { status: 200, body: { covers: wireCovers(latest) } };
  }

  /** 项目那一页回话时添上重做到哪了（后台也是问的时候现算） */
  const dress = (reply: FakeReply | null, { searchParams }: URL): FakeReply | null => {
    const body = reply?.body as { project?: object } | undefined;
    return body?.project ? { ...reply!, body: { ...body, project: { ...body.project, redraw: redraw(Number(searchParams.get('id'))) } } } : reply;
  };

  return { controls, paths: COVERS_PATHS, answer, dress, pick: () => ({ status: 200, body: { path: controls.pick } }) };
}
