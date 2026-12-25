// 一张图、一个动图、一个视频的单独下载和删除（下载与导出第 03 张）：看大图右上角那颗、图上和视频上的右键、播放器「⋯」都用它。
// 文件照后台 files 表的名字认（详情给的 file：图片/ 里的、视频/ 里的），哪一条收藏的另给。
// 看大图开着时这张图下没下要跟着变（点了下载、在别处删了、⌘Z 撤了）：后台说这一条变了就再问一次。
import { useEffect, useState } from 'react';
import type { MediaFiles, Shell } from '../../bridge';
import { downloadTarget, removeTarget } from './fileJobs';

/** done 存好了、pending 排着或正在下、failed 没下成、remote 没下（从原网站看）、gone 原网站已经没有了；和详情给的 state 一样 */
export type FileState = 'done' | 'pending' | 'failed' | 'remote' | 'gone';

/** 哪一条收藏里的哪个文件 */
export interface OneFile {
  item: number;
  name: string;
}

const targetOf = (file: OneFile) => ({ ids: [file.item], file: file.name });

/** 后台回的个数换成一个文件的样子（一个文件只会落在一格里；视频的封面不算） */
export function fileState({ images, videos }: MediaFiles): FileState | null {
  const sum = (key: keyof MediaFiles['images']) => images[key] + videos[key];
  if (sum('done') > 0) return 'done';
  if (sum('waiting') > 0) return 'pending';
  if (sum('failed') > 0) return 'failed';
  if (sum('remote') > 0) return 'remote';
  if (sum('gone') > 0) return 'gone';
  return null;
}

/** 这个文件现在怎样：先照详情给的，后台说这一条变了再问一次；set 让点了按钮的地方先改过来，不等后台说。
 *  问来的记着是哪个文件的：翻到下一张时直接用那一张详情给的，不先闪一下上一张的样子 */
export function useFileState(shell: Shell, file: OneFile | undefined, given: FileState): [FileState, (state: FileState) => void] {
  const key = file ? `${file.item}/${file.name}` : '';
  const [held, setHeld] = useState<{ key: string; state: FileState } | null>(null);
  const item = file?.item;
  const name = file?.name;
  useEffect(() => {
    if (item === undefined || name === undefined) return;
    let alive = true;
    const off = shell.subscribe((event) => {
      if (event.type !== 'changed' || (event.ids !== null && !event.ids.includes(item))) return;
      void shell.mediaFiles.state(targetOf({ item, name })).then((result) => {
        const now = result.ok ? fileState(result.value) : null;
        if (alive && now) setHeld({ key: `${item}/${name}`, state: now });
      });
    });
    return () => {
      alive = false;
      off();
    };
  }, [shell, item, name]);
  return [held?.key === key ? held.state : given, (state) => setHeld({ key, state })];
}

/** 下载一个文件到资料库；what 是「图片」「动图」「视频」；refused：没开始下时叫一声 */
export const downloadFile = (shell: Shell, file: OneFile, what: string, refused?: () => void) =>
  downloadTarget(shell, targetOf(file), { many: false, one: what }, refused);

/** 删除一个已下载的文件；删掉了回 true */
export const removeFile = (shell: Shell, file: OneFile, what: string) =>
  removeTarget(shell, targetOf(file), { label: `删除已下载的${what}`, one: what });
