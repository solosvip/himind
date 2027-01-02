// 假外框照后台的样子回一条收藏里各张图认到哪了（PictureAPI）、认图里的字：只认得经 setDetail 编的详情里写了 file 的图，
// 和检查写进 controls.lists 的（别的来源，没编详情的）；别的都当没有能认的图。一张一张来，认好一张说一声这一条变了。
// 认出什么照 controls.words（文件名 → 字），没写的当图上没有字；controls.failure 写了就是没认成、写它当原因；要停在「在认」：pace.ts 的 pictures。
import { PICTURE_READ_PATH, PICTURES_PATH } from '../pictureWords';
import type { FakeReply } from './fakePages';
import { later } from './pace';

type Wire = Record<string, unknown>;
interface Seen {
  state: 'reading' | 'done' | 'failed';
  text?: string;
  problem?: string;
}
export interface FakePicturesControls {
  words: Record<string, string>;
  failure: string | null;
  /** 收藏编号 → 它的几张图 */
  lists: Record<number, { file: string; src: string | null }[]>;
  /** 认到哪了：「收藏编号/文件名」 */
  seen: Record<string, Seen>;
  /** 每回要认的是哪几张 */
  asked: { id: number; files: string[] }[];
}

type Listed = { file: string; src: string | null; comment: boolean };

/** 一条详情里的图：正文、推文串、引用的那条、评论里的 */
function picturesOf(detail: Wire): Listed[] {
  const mediaOf = (post: Wire, comment: boolean): Listed[] => {
    const article = post.article as Wire | undefined, blocks = (article?.blocks as Wire[] | undefined) ?? [];
    const inside = blocks.flatMap((one) => (one.kind === 'media' ? [one.medium as Wire] : []));
    const own = [...((post.media as Wire[]) ?? []), ...(article?.cover ? [article.cover as Wire] : []), ...inside];
    return own.filter((one) => one.kind === 'image' && one.file && one.state !== 'gone')
      .map((one) => ({ file: String(one.file), src: (one.src as string) ?? null, comment }));
  };
  const posts = [detail.root as Wire, ...((detail.thread as Wire[]) ?? [])];
  const main = posts.flatMap((post) => [...mediaOf(post, false), ...(post.quote ? mediaOf(post.quote as Wire, false) : [])]);
  const under = (comments: Wire[]): Listed[] => comments.flatMap((one) => [...mediaOf(one.post as Wire, true), ...under((one.replies as Wire[]) ?? [])]);
  const all = [...main, ...under((detail.comments as Wire[]) ?? [])];
  return all.filter((one, k) => all.findIndex((first) => first.file === one.file) === k);
}

export function fakePictures(custom: ReadonlyMap<number, unknown>, changed: (ids: number[]) => void) {
  const controls: FakePicturesControls = { words: {}, failure: null, lists: {}, seen: {}, asked: [] };
  const picturesIn = (id: number): Listed[] => {
    const detail = custom.get(id) as Wire | undefined;
    return controls.lists[id]?.map((one) => ({ ...one, comment: false })) ?? (detail ? picturesOf(detail) : []);
  };
  function list(id: number): FakeReply {
    // 评论里的图平时不列，单独认过的才列
    const pictures = picturesIn(id).map((one) => ({ ...one, ...controls.seen[`${id}/${one.file}`] })).filter((one) => !one.comment || one.state);
    return { status: 200, body: { id, pictures: pictures.map(({ comment: _, src, ...one }, k) => ({ ...one, n: k + 1, ...(src && { src }) })) } };
  }
  function read(body: string | undefined): FakeReply {
    const { id, files } = JSON.parse(body ?? '{}') as { id: number; files: string[] };
    const queue = picturesIn(id).map((one) => one.file).filter((file) => files.includes(file)), queued = queue.length;
    if (!queued) return { status: 404, body: { error: '找不到这几张图' } };
    controls.asked.push({ id, files });
    for (const file of queue) controls.seen[`${id}/${file}`] = { state: 'reading' };
    const step = () => later('pictures', () => {
      const file = queue.shift()!;
      controls.seen[`${id}/${file}`] = controls.failure ? { state: 'failed', problem: controls.failure } : { state: 'done', text: controls.words[file] ?? '' };
      changed([id]);
      if (queue.length) step();
    });
    step();
    setTimeout(() => changed([id]), 0);
    return { status: 200, body: { queued } };
  }
  return { controls, answer: (method: string, path: string, body: string | undefined, params: URLSearchParams) => {
    if (path === PICTURE_READ_PATH && method === 'POST') return read(body);
    return path === PICTURES_PATH && method === 'GET' ? list(Number(params.get('id'))) : null;
  } };
}
