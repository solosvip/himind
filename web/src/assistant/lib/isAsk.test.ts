import { expect, test } from 'vitest';
import { isAsk } from './isAsk';

test('问话、叫它做事、说得长的是一句话', () => {
  for (const q of [
    '有条讲旧自行车改电动的，是哪条', '露营灯哪个好', '阳台番茄怎么种', '把没分类的归一下', '帮我找一条', '木工？', '写成报告', '写份报告', '讲旧自行车改成电动助力的那篇',
    'how to fix an old bike', 'what is it', '自行车 电动 改装 电池 花费',
    '开头再细一点', '再短一些', '这句不对',
  ]) expect(isAsk(q), q).toBe(true);
});

test('防：打几个词也被交给助手，白等一趟、白花一回钱', () => {
  for (const q of ['露营灯', '阳台 番茄', '周老师', '@zhou_note', 'GPT-4o 价格', '哪吒', '哪吒 海报', '车把手', '整理', '多少', '写作', '周报 报告', 'old bike repair', '', '？', '？！'])
    expect(isAsk(q), q).toBe(false);
});
