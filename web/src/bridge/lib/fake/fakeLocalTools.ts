// 假外框里的本机 AI 工具（本机 AI 工具第 03、07 张，照后台 AIModelBook 的样子回）：上次找到的几个、正在找、找过哪里。
// 用工具的哪个模型跟着功能走，记在 fakeAI 的 toolModels。
// 「重新找」不真去找：照 findWait 等一会儿，把 found 换上来（没写 found 的照旧）。分给了、这回没找到的照后台补一行「找不到了」。
// 检查和小样经 window.__fakeShell.ai.local 摆布：一上来有哪几个、在不在找、找完换成什么。

/** 后台回的一行（和 AIModelAPI.LocalTool 一样的写法） */
export interface FakeLocalTool {
  id: string;
  name: string;
  state: 'ready' | 'not_logged_in' | 'too_old' | 'not_official' | 'broken';
  note: string;
  version: string | null;
  path: string;
  models: { id: string; name: string }[];
}

export interface FakeLocalControls {
  /** 上次找到的（能用的和装了但用不了的） */
  tools: FakeLocalTool[];
  searching: boolean;
  /** 找完换成这些（null 是照旧） */
  found: FakeLocalTool[] | null;
  /** 找一遍要多久（毫秒） */
  findWait: number;
  /** 找过哪里 */
  looked: string[];
}

/** 认得的本机 AI 工具（后台 LocalToolCatalog 的名单，加上还没接的 Codex） */
const KNOWN: Record<string, string> = { claude: 'Claude Code', agy: 'Antigravity', codex: 'Codex' };
const MISSING_NOTE = '找不到了，可能已卸载或移动';

export function fakeLocalTools() {
  const controls: FakeLocalControls = { tools: [], searching: false, found: null, findWait: 1600, looked: [] };
  let timer: ReturnType<typeof setTimeout> | undefined;

  return {
    controls,
    knows: (id: string) => id in KNOWN,
    /** 名单里本机那一栏：找到的，加上分给了功能、这回没找到的（找不到了） */
    present(used: readonly string[]) {
      type Row = Omit<FakeLocalTool, 'state'> & { state: FakeLocalTool['state'] | 'missing' };
      const local: Row[] = [...controls.tools];
      for (const id of [...new Set(used)].sort()) {
        if (!(id in KNOWN) || local.some((one) => one.id === id)) continue;
        local.push({ id, name: KNOWN[id]!, state: 'missing', note: MISSING_NOTE, version: null, path: '', models: [] });
      }
      return { local, searching: controls.searching, looked: controls.looked };
    },
    find() {
      if (controls.searching) return;
      controls.searching = true;
      clearTimeout(timer);
      timer = setTimeout(() => {
        if (controls.found) controls.tools = controls.found;
        controls.found = null;
        controls.searching = false;
      }, controls.findWait);
    },
    /** 分配时选的模型（和后台一样：两头的空格去掉，空的回默认 null；以「-」开头、有空白的不收，回 undefined） */
    model(typed: unknown): string | null | undefined {
      const model = String(typed ?? '').trim();
      if (model.startsWith('-') || /\s/.test(model)) return undefined;
      return model || null;
    },
    /** 点「测试」：能用的通，别的照它的说明回 */
    test(id: string) {
      const tool = controls.tools.find((one) => one.id === id);
      if (!tool) return { ok: false, seconds: 0, message: `${KNOWN[id] ?? id} ${MISSING_NOTE}` };
      return tool.state === 'ready' ? { ok: true, seconds: 3.4, message: '' } : { ok: false, seconds: 0.4, message: tool.note };
    },
  };
}
