// 假外框里「收藏、知识库和提示词」那几条（知识库第 07 张，照后台 app/Sources/Agent/Window/ReadingRoutes.swift 的样子回）：允许看、允许存没有都记在内存里，刷新复原。
// 检查经 window.__fakeShell.local.reading 摆布；小样能在地址后面写 ?reading=on 一上来就是允许着的。
import { READING_CHANGE_PATH, READING_GUIDE_PATH, READING_PATH, READING_PATHS } from '../readingProtocol';

type Reply = { status: number; body: unknown };

export interface FakeReadingControls {
  on: boolean;
  /** 还允许往里存 */
  saving: boolean;
  /** 端口被别的程序占着时后台说的那句；null 是开着 */
  error: string | null;
  /** 复制给 AI 的那段说明 */
  guide: string;
}

export function fakeReading(search: string) {
  const controls: FakeReadingControls = {
    on: new URLSearchParams(search).get('reading') === 'on',
    saving: false,
    error: null,
    guide: '请帮我接入 himind。接入后，你可以搜索和阅读我的收藏、知识库和提示词。\n\n- 地址：http://127.0.0.1:17862/mcp\n- 请求头：Authorization: Bearer hm-example',
  };
  const state = (): Reply => ({ status: 200, body: { on: controls.on, saving: controls.saving, ...(controls.error ? { error: controls.error } : {}) } });
  return {
    controls,
    paths: READING_PATHS,
    answer(method: string, path: string, raw: string | undefined): Reply {
      if (method !== (path === READING_PATH ? 'GET' : 'POST')) return { status: 405, body: { error: `${path} 不收 ${method}` } };
      if (path === READING_GUIDE_PATH) return controls.on ? { status: 200, body: { text: controls.guide } } : { status: 409, body: { error: '尚未允许其他 AI 查阅' } };
      if (path === READING_CHANGE_PATH) {
        const change = JSON.parse(raw ?? '{}') as { on?: boolean; saving?: boolean };
        controls.on = change.on ?? controls.on;
        controls.saving = change.saving ?? controls.saving;
      }
      return state();
    },
  };
}
