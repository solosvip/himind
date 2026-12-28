// 按意思搜的结果（搜索第 05 张，后台的 SemanticAPI）：后台排好的一串（最多 200 条，最像的在前），一次全装上，
// 不按时间排、不往两头接着装，所以没有时间轴（App 照 FeedScope.meaning 不放）。对外和按时间的那张一样是 ItemsFeed，列表、详情不用分两种。
// 第一次搜要加载模型时后台先回「正在准备」：这一张写「正在准备语义搜索」（status 还是 loading，message 写着），马上带 wait 再问一回，好了直接换上结果。
// himind 升级改了版本单、头一回用要先补装库（后台写 updating，本地模型统一管理第 02 张）：写「正在更新语义搜索要用的库」，要几分钟——
// 带 wait 的后台也只等一会儿，还在补就照旧回 updating，这里接着带 wait 问，补完换上结果（补不成后台只按关键词搜，也是换上结果）。
// 内存不够、后台的转文字为这一回搜索停下让路（后台写 paused，本地模型统一管理第 04 张）：右下角弹提示条「可用内存较低，转写先暂停，让搜索先用」。
// 后台说哪几条变了：在这一串里（或者是详情开着的那条）就按编号再要、原地换上（标已读、标星、图片下好了）；不在的不管——
// 新存的不往搜索结果里插，免得排好的顺序乱跳，要的话重新搜一回。后台说「全部重取」、断开又连上：重新搜一回。
// 标记（patch）、收起来（leave、stay、drop）和按时间的那张一样。
// 搜图片、视频（搜索第 07 张）：照 scope.meaning.what 问；每条命中的那张图、那一秒记在 hits 里（列表那一行框出来，点开详情到那里）。
// 够不够像后台划了线（待定第 260 张）：说不准的记着 near，一条够得上的都没有的记着 looked，列表照它们写。
import type { SemanticQuery, SemanticResults, Shell } from '../../bridge';
import { showToast } from '../../parts';
import { memoryYieldText, UPDATE_ONCE } from '../../shared';
import { createFeedCore, type ItemsFeed } from './feedCore';
import type { FeedScope } from './itemsFeed';

/** 第一次搜要加载模型时列表写的（导出只给小测试用） */
export const PREPARING = '正在准备语义搜索';
/** 升级以后头一回用、先补装库时列表写的 */
export const UPDATING = `正在更新语义搜索的组件（${UPDATE_ONCE}）`;

export function createRankedFeed(shell: Shell, source: string | undefined, scope: FeedScope): ItemsFeed {
  const query: SemanticQuery = {
    source,
    // 按意思搜只在搜索结果页，条件里的分类是编号；尚未归类那一页没有按意思搜
    category: scope.category === 'none' ? undefined : scope.category,
    author: scope.author,
    search: { ...scope.search, q: scope.search?.q?.trim() ?? '' },
    comments: scope.meaning?.comments,
    what: scope.meaning?.what,
  };
  const core = createFeedCore(shell, { items: [], start: 0, total: 0, counted: true, status: 'loading', held: null }, {
    all() {
      wantAll = true;
      kick();
    },
    ids(ids) {
      for (const id of ids) wantIds.add(id);
      kick();
    },
  });
  /** 第几回搜：又搜了一回，前一回回来晚了不换上 */
  let turn = 0;
  let wantAll = false;
  const wantIds = new Set<number>();
  let running = false;

  function kick() {
    if (!running) void work();
  }

  async function work() {
    running = true;
    while (wantAll || wantIds.size > 0) {
      if (wantAll) {
        wantAll = false;
        wantIds.clear();
        await search();
      } else {
        const ids = [...wantIds];
        wantIds.clear();
        await update(ids);
      }
    }
    running = false;
  }

  async function search() {
    turn += 1;
    const mine = turn;
    let result = await shell.semantic(query);
    if (mine !== turn) return;
    if (result.ok) yielded(result.value);
    if (result.ok && result.value.preparing) {
      core.set({ ...core.state, status: 'loading', message: result.value.updating ? UPDATING : PREPARING });
      result = await shell.semantic({ ...query, wait: true });
      if (mine !== turn) return;
      if (result.ok) yielded(result.value);
      while (result.ok && result.value.preparing && result.value.updating) {
        core.set({ ...core.state, status: 'loading', message: UPDATING });
        result = await shell.semantic({ ...query, wait: true });
        if (mine !== turn) return;
      }
    }
    if (!result.ok) return core.failed(result);
    const { near, looked } = result.value;
    const items = result.value.items.filter((item) => !item.trashed);
    const hits = new Map(result.value.hits.flatMap((hit) => (hit.media ? [[hit.id, hit.media] as const] : [])));
    core.set({ items, start: 0, total: items.length, counted: true, status: 'ready', hits, ...(near && { near }), ...(looked && { looked }) });
    const heldId = core.heldId;
    if (heldId !== null && !items.some((item) => item.id === heldId)) await update([heldId]);
  }

  /** 后台的转文字为这一回让了路：弹提示条（后台只在让路的那一回写，接着搜的不写，不会一直弹） */
  function yielded(results: SemanticResults) {
    if (results.paused) showToast(memoryYieldText(results.paused), { icon: 'info' });
  }

  async function update(ids: number[]) {
    const inside = new Set(core.state.items.map((item) => item.id));
    const wanted = ids.filter((id) => inside.has(id) || id === core.heldId);
    if (wanted.length === 0) return;
    const result = await shell.lookup(wanted);
    if (!result.ok) return core.failed(result);
    // 再要时已经没有了的（彻底删掉了）、挪进废纸篓的拿掉；正在收起来的先留着。等回话时又变了的照最新的算
    const { state: now, heldId, leaving } = core;
    const fresh = new Map(result.value.filter((item) => !item.trashed).map((item) => [item.id, item]));
    const asked = new Set(wanted);
    const items = now.items.flatMap((item) => {
      if (!asked.has(item.id)) return [item];
      const next = fresh.get(item.id);
      return next ? [next] : leaving.has(item.id) ? [item] : [];
    });
    const held = heldId !== null && asked.has(heldId) ? (fresh.get(heldId) ?? (leaving.has(heldId) ? now.held : null)) : undefined;
    core.set({ ...now, items, total: items.length, held });
  }

  return {
    ...core.shared,
    // 一次全装上了：看到哪都不用接着装
    viewing() {},
    goTo: (id) => Promise.resolve(core.state.items.some((item) => item.id === id)),
    // 没有时间轴
    goToTime: () => Promise.resolve(null),
    cancel() {},
    drop(ids) {
      const gone = new Set(ids);
      for (const id of ids) core.leaving.delete(id);
      const { state } = core;
      const items = state.items.filter((item) => !gone.has(item.id));
      const held = state.held && gone.has(state.held.id) ? null : state.held;
      core.set({ ...state, items, total: items.length, held });
    },
  };
}
