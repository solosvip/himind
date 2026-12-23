// 新原型里的 Reddit 帖子点开时，假外框照后台的样子回的详情（Reddit这条线第 02 张；app/Sources/Agent/Collect/RedditDetail.swift）：
// 原帖照长文给（标题、一段段 Markdown），reddit 一项写版块、帖子标签、赞同比例；评论一层层，楼主回的标出来，有一条写着页面上没展开的还有几条。
// 新原型只有标题、中文摘要、赞数和评论数：原帖、评论的英文都是这里编的（照 Reddit 上常见的样子），按帖子编号挑，每次一样。
import { face, picture } from './pictures';

export interface RedditSeed {
  id: number;
  url: string;
  author: string;
  pic: number | null;
  board: string;
  title: string;
  at: string;
  score: number;
  comments: number;
  /** 新原型里有封面的：当成一张图的帖子 */
  cover: { w: number; h: number } | null;
}

const FLAIRS = ['Discussion', 'Tutorial | Guide', 'Resources', 'Question | Help'];

const BODY = [
  'I kept seeing people say this needs a big machine, so I tried it on the cheapest setup I own. **Short version: it works**, as long as you are patient.',
  'What I did:\n\n- Used a quantized build instead of the full one\n- Ran it in small batches overnight\n- Kept everything else closed while it ran',
  '> Slow is fine if it runs while you sleep.',
  'Happy to answer questions. Numbers are from my own machine, so your mileage may vary.',
];

const PEOPLE = ['quiet_otter', 'byte_wizard', 'mellow_ops', 'notebook_nerd', 'tiny_founder', 'prompt_smith'];

interface Said {
  who: number | 'op';
  text: string;
  score: number;
  replies?: Said[];
  more?: number;
}

const THREAD: Said[] = [
  {
    who: 0,
    text: 'Which quantization did you end up using? I tried the smallest one and the results were noticeably worse.',
    score: 312,
    replies: [
      {
        who: 'op',
        text: 'The 4-bit one. The 2-bit build was too lossy for me as well.',
        score: 154,
        replies: [{ who: 1, text: 'Same experience here. 4-bit is the **sweet spot** on 8GB.', score: 41, more: 3 }],
      },
    ],
  },
  { who: 2, text: 'Saving this. Running things overnight is such an underrated trick.', score: 96 },
  { who: 3, text: 'How long did a full run take?', score: 18, replies: [{ who: 'op', text: 'About six hours for the whole library.', score: 12 }] },
];

/** 一篇的详情（后台给窗口的样子） */
export function redditDetail(seed: RedditSeed): unknown {
  const day = new Date(seed.at);
  const when = (hours: number) => new Date(day.getTime() - hours * 3_600_000).toISOString();
  const pick = <T>(list: readonly T[], n = 0) => list[(seed.id + n) % list.length]!;
  let next = 0;
  const comment = (one: Said): unknown => {
    const n = ++next;
    const handle = one.who === 'op' ? seed.author : pick(PEOPLE, one.who);
    const pic = one.who === 'op' ? seed.pic : (seed.id + n) % 3 === 0 ? null : 900 + ((seed.id + n) % 40);
    return {
      by_author: one.who === 'op',
      post: {
        id: `c${seed.id}x${n}`,
        url: `${seed.url}c${n}/`,
        author_handle: handle,
        author_name: handle,
        ...(pic === null ? {} : { avatar: face(pic) }),
        text: one.text,
        published_at: when(30 - n),
        stats: { likes: one.score },
        media: [],
        quote: [],
        translatable: true,
      },
      replies: (one.replies ?? []).map(comment),
      ...(one.more ? { more: one.more } : {}),
    };
  };
  const media = seed.cover
    ? [{ kind: 'image', width: seed.cover.w, height: seed.cover.h, src: picture(seed.id, seed.cover.w, seed.cover.h), state: 'remote', file: '1.webp' }]
    : [];
  return {
    id: seed.id,
    source: 'reddit',
    url: seed.url,
    saved_at: seed.at,
    file: `/Users/me/himind资料库/收藏/Reddit/@${seed.author}/${seed.at.slice(0, 10)} ${seed.title.slice(0, 20)}/内容.md`,
    root: {
      id: `p${seed.id}`,
      url: seed.url,
      author_handle: seed.author,
      author_name: seed.author,
      ...(seed.pic === null ? {} : { avatar: face(seed.pic) }),
      text: '',
      published_at: when(32),
      stats: { likes: seed.score, replies: seed.comments },
      media,
      quote: [],
      article: { title: seed.title, blocks: BODY.map((text) => ({ kind: 'markdown', text })) },
      translatable: true,
      reddit: { board: seed.board, flair: pick(FLAIRS), upvote_ratio: 0.95 },
    },
    thread: [],
    comments: THREAD.map(comment),
  };
}
