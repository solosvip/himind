// 推文串（作者自己接着发的那几条）：一条接一条往下排，头像之间一条连续的细线；每条写「推文串 2/5」。
// 左右不另留白：头像和主推文对齐在同一条内容线上。
import type { Post } from '../../bridge';
import { PostRow } from './PostRow';

export function Thread({ posts, onOpen }: { posts: readonly Post[]; onOpen(url: string): void }) {
  const total = posts.length + 1;
  return (
    <section className="thread" aria-label="推文串">
      {posts.map((post, n) => (
        <PostRow key={post.id} post={post} className="thread-item" note={`推文串 ${n + 2}/${total}`} continues={n < posts.length - 1} onOpen={onOpen} />
      ))}
    </section>
  );
}
