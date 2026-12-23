// Reddit 帖子的详情（Reddit这条线第 02 张）：后台照样例写的网页读得懂（app/Tests/Samples/WindowMessages.json 的 redditDetail，
// Swift 那边 ShellTests/RedditDetailSamplesTests 照同一份核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseDetail } from './detailProtocol';

const clone = () => JSON.parse(JSON.stringify(samples.redditDetail)) as Record<string, any>;

test('版块、帖子标签、赞同比例读出来；原帖是一段段 Markdown；评论里没展开的写几条，没有的不写', () => {
  const detail = parseDetail(clone())!;
  expect(detail.root.reddit).toEqual({ board: 'r/LocalLLaMA', flair: 'Discussion', upvoteRatio: 0.75, link: null, crosspost: null });
  expect(detail.root.article?.blocks).toEqual([
    { kind: 'markdown', text: 'First paragraph with **bold**.' },
    { kind: 'markdown', text: '- one\n- two' },
  ]);
  expect(detail.root.stats).toEqual({ replies: 610, reposts: null, likes: 1700, views: null });
  const [first] = detail.comments;
  expect(first!.more).toBeUndefined();
  expect(first!.replies[0]!.more).toBe(3);
  expect(first!.replies[0]!.byAuthor).toBe(true);
  // 评论不带 reddit 那一项（防：读成别的帖子的版块）
  expect(first!.post.reddit).toBeUndefined();
});

test('转帖（第 07 张）：原帖的地址和原帖在哪个版块读出来', () => {
  const raw = clone();
  raw.root.reddit.link = 'https://www.reddit.com/r/OtherBoard/comments/1orig01/the_original/';
  raw.root.reddit.crosspost = 'r/OtherBoard';
  expect(parseDetail(raw)!.root.reddit).toMatchObject({ link: raw.root.reddit.link, crosspost: 'r/OtherBoard' });
});

test('reddit 那一项写得不对整条算读不懂（防：半截显示，版块写成 undefined、赞同 9500%）', () => {
  const bad = [
    (d: Record<string, any>) => (d.root.reddit.upvote_ratio = 95),
    (d: Record<string, any>) => delete d.root.reddit.board,
    (d: Record<string, any>) => (d.root.reddit.flair = 3),
    (d: Record<string, any>) => (d.root.reddit.crosspost = 7),
    (d: Record<string, any>) => (d.comments[0].replies[0].more = -1),
  ];
  for (const change of bad) {
    const raw = clone();
    change(raw);
    expect(parseDetail(raw)).toBeNull();
  }
});
