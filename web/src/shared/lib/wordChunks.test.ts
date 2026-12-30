// 大标题按词折行：编的几条标题，该连着的连着，接起来一字不差。
import { describe, expect, it } from 'vitest';
import { wordChunks } from './wordChunks';

/** 这几个词各自整个落在某一块里（不会被折成两行） */
const whole = (title: string, ...words: string[]) => {
  const chunks = wordChunks(title);
  expect(chunks.join('')).toBe(title);
  for (const word of words) expect(chunks.some((one) => one.includes(word)), `「${word}」在 ${chunks.join(' | ')}`).toBe(true);
};

describe('大标题按词折行', () => {
  it('分词切碎的词并回去：一个词不拆到两行', () => {
    whole('手冲发酸怎么调', '手冲', '发酸', '怎么');
    whole('链条上油看声音，不看公里数', '链条', '声音', '公里数');
    whole('为什么 2026 年还在用纸质笔记本？', '笔记本？', '为什么');
    whole('闷蒸三十秒，再分三段注水', '闷蒸', '注水');
    whole('盆土多干再浇', '盆土');
  });

  it('数字跟着后面的量词走，中间有空格也一样', () => {
    whole('阳台种花第一年要注意的 3 个问题', '3 个', '第一年');
    whole('每天只用 5 分钟整理收件箱', '5 分钟', '收件箱');
    whole('两百公里要带几瓶水', '两百公里', '几瓶');
    whole('1:15 粉水比从哪开始', '1:15');
    whole('做完 70 题才看出 3 处差别', '70 题', '3 处');
    // 英文的单位、两个字的单位、一段范围也一样（防：「2」落在行尾，「GB」跑到下一行）
    whole('下载要占 2 GB，等 6～7 天', '2 GB', '6～7 天');
    whole('倒 240 毫升水，等 21–25 秒', '240 毫升', '21–25 秒');
  });

  it('标点不落到行首，开头的引号不落到行尾', () => {
    for (const chunk of wordChunks('《厨房里的化学》读书笔记：先读哪三章？')) {
      expect(chunk).not.toMatch(/^[，。！？：、》」]/);
      expect(chunk).not.toMatch(/[《「（]$/);
    }
  });

  it('不是一个字一块地糊在一起：长标题有好几处能折', () => {
    expect(wordChunks('阳台种花第一年要注意的 3 个问题').length).toBeGreaterThanOrEqual(5);
    expect(wordChunks('把一周的晚饭提前备好的办法').length).toBeGreaterThanOrEqual(4);
  });

  it('英文和空格照原样', () => {
    whole('用 AI 陪孩子写作业', 'AI', '孩子', '作业');
    whole('a one-take video in 2026', 'one-take', 'video');
  });
});
