// 「图片文字」那一行列哪些图：正文、推文串、引用的那条里的图片，从上往下数第几张；评论里的图平时不列，在图上右键单独认过的才列在后面。
// 动图、视频不算；原网站已经拿不到的也不算。同一张图出现两回只列一回。
import type { Comment, Detail, DetailMedium, Post } from '../../bridge';
import type { PictureText } from '../../picture-text';
import { mediaOf } from './detailVideos';

const commentPosts = (list: readonly Comment[]): Post[] => list.flatMap((one) => [one.post, ...commentPosts(one.replies)]);
const readable = (one: DetailMedium) => one.kind === 'image' && one.file !== null && (one.state !== 'gone' || one.words !== undefined);

export function detailPictures(detail: Detail): PictureText[] {
  const main = [detail.root, ...detail.thread].flatMap((post) => [...mediaOf(post), ...(post.quote ? mediaOf(post.quote) : [])]).filter(readable);
  const asked = commentPosts(detail.comments).flatMap(mediaOf).filter((one) => readable(one) && one.words);
  const files = new Map([...main, ...asked].map((one) => [one.file!, one]));
  return [...files.values()].map((one, n) => ({ file: one.file!, src: one.src, number: n + 1, ...(one.words && { words: one.words }) }));
}
