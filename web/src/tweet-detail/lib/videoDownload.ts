// 详情里视频的「另下一档」（媒体下载第 03 张）：叫后台下，下好了后台说这一条变了、详情跟着重要一遍（视频左上角先写「在下」，下好换成本机那份）。
// 「删除已下载的视频」（下载与导出第 03 张）：media-files 删、提示条带撤销，删完详情跟着换成原网站那档。
// 「导出视频 ▸」（下载与导出第 04 张）：交给 media-files 的导出那件活，名字照视频所在那条推文起（nameOf）。
// 没开始下（后台没开、这个视频不在了）提示条说为什么。推文、推文串、评论、长文里的视频都经这里，用上下文传下去，不一层层递。
import { createContext, useContext } from 'react';
import type { Shell } from '../../bridge';
import { exportVideo, removeFile } from '../../media-files';
import { showToast } from '../../parts';
import { qualityName, type VideoActions } from '../../tweet';

export const VideoActionsContext = createContext<VideoActions | undefined>(undefined);
export const useVideoActions = () => useContext(VideoActionsContext);

export const makeVideoActions = (shell: Shell, item: number, nameOf: (file: string) => string): VideoActions => ({
  download: (file, lines) => void downloadVideo(shell, item, file, lines),
  export: (file, lines) => exportVideo(item, { file, lines, name: nameOf(file) }),
  remove: (file) => void removeFile(shell, { item, name: file }, '视频'),
});

async function downloadVideo(shell: Shell, item: number, file: string, lines: number) {
  const result = await shell.downloadVideo(item, file, lines);
  if (!result.ok) showToast(`下载未开始：${result.reason === 'offline' ? '无法连接后台' : result.message}`, { icon: 'alert' });
  // 几 p 照常见几档写（待定第 23 张）
  else showToast(`正在下载 ${qualityName({ lines })}，完成后将替换原有版本`, { icon: 'download' });
}
