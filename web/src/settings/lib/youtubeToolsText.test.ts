import { expect, test } from 'vitest';
import type { YouTubeToolsStatus } from '../../bridge';
import { toolsDone, toolsRow } from './youtubeToolsText';

// 设置「视频转写」里「YouTube 工具」那一行（YouTube这条线第 08 张）：说明和按钮照下好没有写，做完时提示条说结果

const at = new Date('2026-12-18T05:30:00Z');
const tools = (more: Partial<YouTubeToolsStatus>): YouTubeToolsStatus => ({
  state: 'missing',
  progress: 0,
  error: null,
  ytdlp: null,
  deno: null,
  checkedAt: null,
  ...more,
});
const ready = tools({ state: 'ready', ytdlp: '2026.12.12', deno: '2.9.9', checkedAt: '2026-12-18T02:30:00Z' });

test('没下过写多大、用在哪，点「下载」；在下写几成、按不了；没下成写原因、点「重试」', () => {
  expect(toolsRow(tools({}), null, at)).toEqual({ desc: '未下载 · 约 80 MB · 用于转写无字幕的 YouTube 视频', button: '下载', action: 'download' });
  expect(toolsRow(tools({ state: 'downloading', progress: 0.42 }), null, at)).toMatchObject({ desc: '正在下载 42%', action: null });
  expect(toolsRow(tools({ state: 'failed', error: '无法连接 GitHub' }), null, at)).toMatchObject({ desc: '下载失败：无法连接 GitHub', button: '重试', action: 'download' });
});

test('下好了写两样的版本和上回什么时候看过新版，点「检查更新」；看新版、换新版时按不了；换新版没成写「更新失败」、原因放悬停说明', () => {
  expect(toolsRow(ready, null, at)).toEqual({ desc: 'yt-dlp 2026.12.12 · Deno 2.9.9 · 3小时前已检查更新', button: '检查更新', action: 'update' });
  expect(toolsRow({ ...ready, state: 'downloading' }, null, at)).toMatchObject({ desc: '正在检查更新', action: null });
  expect(toolsRow({ ...ready, state: 'downloading', progress: 0.5 }, null, at)).toMatchObject({ desc: '正在更新 50%', action: null });
  expect(toolsRow({ ...ready, error: '两次下载均未通过校验' }, null, at)).toMatchObject({
    desc: 'yt-dlp 2026.12.12 · Deno 2.9.9 · 更新失败，下次使用时重试',
    title: '两次下载均未通过校验',
    action: 'update',
  });
});

test('读不到时说原因、按不了（防：没读到就让点「下载」）', () => {
  expect(toolsRow(undefined, null, at)).toMatchObject({ desc: '正在读取', action: null });
  expect(toolsRow(undefined, '无法连接后台', at)).toMatchObject({ desc: '无法读取：无法连接后台', action: null });
});

test('点了以后做完：头一回下好、没下成、换了新版、已是最新、看新版没成各说一句；还在做不说', () => {
  expect(toolsDone(tools({}), tools({ state: 'downloading' }))).toBeNull();
  expect(toolsDone(tools({}), ready)).toEqual({ text: 'YouTube 工具已下载', alert: false });
  expect(toolsDone(tools({}), tools({ state: 'failed', error: '无法连接 GitHub' }))).toEqual({ text: 'YouTube 工具下载失败：无法连接 GitHub', alert: true });
  expect(toolsDone(ready, { ...ready, ytdlp: '2026.12.20' })).toEqual({ text: 'YouTube 工具已更新到最新版本', alert: false });
  expect(toolsDone(ready, ready)).toEqual({ text: 'YouTube 工具已是最新版本', alert: false });
  expect(toolsDone(ready, { ...ready, error: '无法连接 GitHub' })).toEqual({ text: '检查更新失败：无法连接 GitHub', alert: true });
});
