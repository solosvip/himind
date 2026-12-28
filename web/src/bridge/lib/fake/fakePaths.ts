// 假外框的「内容.md 在哪」（第 17 张工单，照后台的 Library+Paths.swift）：编一个照资料库规矩起名的路径
// （收藏/X/@作者/发布日期 开头约 20 个字/内容.md），只存了链接、还没补全的没有文件、不给。
import { parsePaths, PATHS_PATH } from '../pathProtocol';
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';

/** 假资料库在哪 */
export const FAKE_LIBRARY = '/Users/me/himind资料库';

/** 这一条的 内容.md 在哪（文件夹名照 FolderName.swift：发布日期加正文开头，去掉链接和符号） */
export function fakeFile(item: WireItem): string {
  const day = item.published_at.slice(0, 10);
  const words = item.lead.replace(/https?:\/\/\S+/g, '').replace(/[^\p{L}\p{N} ]+/gu, ' ').replace(/\s+/g, ' ').trim().slice(0, 20).trim() || '图片';
  // 推文放在 X/@账号 下；别的来源（第 31 张起，只在检查里有）放在来源名/作者名下
  // 自己拖进来的视频、文件没有作者：直接放在来源名下
  const by = item.author_name || item.author_handle;
  const folder = item.source === 'x' ? `X/@${item.author_handle}` : `${FOLDERS[item.source] ?? item.source}${by ? `/${by}` : ''}`;
  return `${FAKE_LIBRARY}/收藏/${folder}/${day} ${words}/内容.md`;
}

/** 别的来源在资料库里的文件夹名（和侧栏写的名字一样） */
const FOLDERS: Record<string, string> = { wechat: '公众号', reddit: 'Reddit', web: '网页', xhs: '小红书', ins: 'Instagram', douyin: '抖音', bili: '哔哩哔哩', youtube: 'YouTube', video: '视频', file: '文件' };

export function answerPaths(items: readonly WireItem[], path: string, params: URLSearchParams): FakeReply | null {
  if (path !== PATHS_PATH) return null;
  const ids = (params.get('ids') ?? '').split(',').map(Number);
  if (!ids.length || ids.some((id) => !Number.isInteger(id) || id <= 0)) return { status: 400, body: { error: 'ids 要 1～3000 个收藏的编号，用逗号隔开' } };
  const seen = new Set<number>();
  const paths = ids.flatMap((id) => {
    const item = seen.has(id) ? undefined : items.find((one) => one.id === id);
    seen.add(id);
    return item && !item.needs_completion ? [{ id, path: fakeFile(item) }] : [];
  });
  const body = { paths };
  // 和后台写的一样读得懂（写错了这里先发现）
  if (!parsePaths(body)) return { status: 500, body: { error: '假外框编的路径读不懂' } };
  return { status: 200, body };
}

/** 在访达里显示一条收藏（公众号这条线第 21 张，照外框的 Bridge+RevealItem）：有 内容.md 的回它的路径，只存了链接、没有这一条的说找不到 */
export function revealFile(items: readonly WireItem[], id: number, revealed: number[]): FakeReply {
  const item = items.find((one) => one.id === id);
  if (!item || item.needs_completion) return { status: 404, body: { error: '找不到这一条的文件，可能已被移动或删除' } };
  revealed.push(id);
  return { status: 200, body: { path: fakeFile(item) } };
}
