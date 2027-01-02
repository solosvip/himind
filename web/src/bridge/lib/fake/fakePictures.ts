// 假外框照后台的样子认图里的字：只认得经 setDetail 编的详情里写了 file 的图。一张一张来，认好一张说一声这一条变了。
// 认出什么照 controls.words（文件名 → 字），没写的当图上没有字；要停在「在认」：pace.ts 的 pictures。
import { PICTURE_READ_PATH } from '../pictureWords';
import type { FakeReply } from './fakePages';
import { later } from './pace';

type Wire = Record<string, unknown>;
export interface FakePicturesControls {
  words: Record<string, string>;
  /** 每回要认的是哪几张 */
  asked: { id: number; files: string[] }[];
}

/** 一条详情里的图：正文、推文串、评论里的 */
function picturesOf(detail: Wire): Wire[] {
  const posts: Wire[] = [], walk = (comments: Wire[]) => comments.forEach((one) => (posts.push(one.post as Wire), walk((one.replies as Wire[]) ?? [])));
  posts.push(detail.root as Wire, ...((detail.thread as Wire[]) ?? []));
  walk((detail.comments as Wire[]) ?? []);
  return posts.flatMap((post) => {
    const article = post.article as Wire | undefined, blocks = (article?.blocks as Wire[] | undefined) ?? [];
    const inside = blocks.flatMap((one) => (one.kind === 'media' ? [one.medium as Wire] : []));
    return [...((post.media as Wire[]) ?? []), ...(article?.cover ? [article.cover as Wire] : []), ...inside].filter((one) => one.kind === 'image' && one.file);
  });
}

export function fakePictures(custom: ReadonlyMap<number, unknown>, changed: (ids: number[]) => void) {
  const controls: FakePicturesControls = { words: {}, asked: [] };
  function read(body: string | undefined): FakeReply {
    const { id, files } = JSON.parse(body ?? '{}') as { id: number; files: string[] }, detail = custom.get(id) as Wire | undefined;
    const mine = detail ? picturesOf(detail).filter((one) => files.includes(String(one.file))) : [];
    if (!mine.length) return { status: 404, body: { error: '找不到这几张图' } };
    controls.asked.push({ id, files });
    for (const one of mine) one.words = { state: 'reading' };
    const queue = [...new Set(mine.map((one) => String(one.file)))], queued = queue.length;
    const step = () => later('pictures', () => {
      const file = queue.shift()!;
      for (const one of mine) if (one.file === file) one.words = { state: 'done', text: controls.words[file] ?? '' };
      changed([id]);
      if (queue.length) step();
    });
    step();
    setTimeout(() => changed([id]), 0);
    return { status: 200, body: { queued } };
  }
  return { controls, answer: (method: string, path: string, body: string | undefined) =>
    (path === PICTURE_READ_PATH && method === 'POST' ? read(body) : null) };
}
