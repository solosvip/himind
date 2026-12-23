// YouTube 视频的详情照后台的样子编一份（YouTube这条线第 05 张，照 app 里的 YouTubeDetail.swift）：
// 标题、简介按空行分段（纯文字段落，不当 Markdown），数字只有观看和赞；标题和简介合起来不是中文的标能翻（和后台一样照字看）。
// YouTube 的评论不存（12-17 用户定），没有评论。新原型里的那几条（数据-收藏.js）和检查自己加的都照这个编。
import type { WireItem } from '../protocol';
import { fakeFile } from './fakePaths';

export function youtubeDetail(item: WireItem, summary: string): unknown {
  const views = 10_000 + (item.id % 97) * 1_234;
  return {
    id: item.id,
    source: 'youtube',
    url: item.url,
    saved_at: item.saved_at,
    file: fakeFile(item),
    root: {
      id: new URL(item.url).searchParams.get('v') ?? String(item.id),
      url: item.url,
      author_handle: item.author_handle,
      author_name: item.author_name,
      ...(item.avatar ? { avatar: item.avatar } : {}),
      text: '',
      published_at: item.published_at,
      stats: { views, likes: Math.round(views / 40) },
      media: [],
      quote: [],
      article: { title: item.lead, blocks: summary.split(/\n\s*\n/).filter((one) => one.trim()).map((text) => ({ kind: 'paragraph', text })) },
      // 后台把标题和简介合起来看：不是中文才带「能翻」，是中文的这一项不写（只认 true、写 false 整份详情不认；新原型那几条简介是中文的，不带）
      ...(/\p{Script=Han}/u.test(item.lead + summary) ? {} : { translatable: true }),
    },
    thread: [],
    comments: [],
  };
}

/** 检查给一条加视频详情（putMedia）时：是 YouTube 的，照它的简介顺带编一份这一条的详情（标题简介能翻、数字那一行另外要） */
export function putYouTube(items: readonly WireItem[], media: { id: number; summary?: unknown }, details: Map<number, unknown>) {
  const item = items.find((one) => one.id === media.id);
  if (item?.source === 'youtube') details.set(item.id, youtubeDetail(item, typeof media.summary === 'string' ? media.summary : ''));
}
