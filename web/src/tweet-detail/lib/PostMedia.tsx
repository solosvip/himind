// 一条推文、一篇 Reddit 帖子带的图和视频（推文详情的 PostBody 原来自己写的，Reddit这条线第 02 张挪出来两边一起用）：
// 不裁、一张张往下排，点了看大图，右键多看大图、下载、导出；只在备份里的盖「从备份恢复」；视频在窗口里放、能另下一档。
// 外框、开着的是哪一条、视频怎么下从详情那一层拿（postFrame），不一层层递。post 是画出来的那份（翻译过的照译文）。
import type { Post } from '../../bridge';
import { MediaStack } from '../../tweet';
import { canView, postImageEntries, viewPost } from '../../viewer';
import { stackRestore } from './detailRestore';
import { useDetailShell } from './detailShell';
import { useVideoActions } from './videoDownload';

export function PostMedia({ post, onOpen }: { post: Post; onOpen(url: string): void }) {
  const videoActions = useVideoActions();
  const files = useDetailShell();
  return (
    <MediaStack
      media={post.media}
      onOpen={onOpen}
      view={{
        can: canView,
        open: (n, from) => viewPost(post, n, from, files?.item),
        entries: files ? (n, from) => postImageEntries(files.shell, post, n, from, files.item) : undefined,
        restore: files ? stackRestore(files.item, files.backup) : undefined,
      }}
      videoActions={videoActions}
    />
  );
}
