// 假外框的知识库（第 1 段第 34 张工单）：推文没有标题时假装 AI 起一个（照新原型 入库.js 的 titleOf）；新原型一节一节的条目拼成 Obsidian 写法的 MD。
import { describe, expect, test } from 'vitest';
import { entryMd, titleOf } from './fakeKb';

describe('推文起标题', () => {
  test('取第一句，去掉「发现一个宝藏」「结论先放这」这类引子，结尾不留标点', () => {
    // 防：「…实测了一晚上，结论先放这：」这样半句话当标题
    expect(titleOf('发现一个宝藏：会议录音直接拖进去，3 分钟出纪要和待办清单，全程在本地跑。')).toBe('会议录音直接拖进去，3 分钟出纪要和待办清单');
    expect(titleOf('免费抠图实测了一晚上，结论先放这：\n第一个……')).toBe('免费抠图实测了一晚上');
  });

  test('太长的从头取到 24 个汉字宽（英文字母算半个），在逗号处断', () => {
    const title = titleOf('一二三四五六七八九十一二三四五六七八九十，再往后的半句就放不下了，更后面的也是。');
    expect(title).toBe('一二三四五六七八九十一二三四五六七八九十');
  });

  test('英文字母算半个字宽，在破折号处断，结尾的破折号去掉', () => {
    expect(titleOf('Golden hour street editorial — a woman in an oversized beige suit')).toBe('Golden hour street editorial');
  });
});

describe('条目拼成 MD', () => {
  test('提示框写成 Obsidian 的 > [!tip]；没有表头的表配「字段 / 内容」；最后是认知时间线', () => {
    const md = entryMd(
      [
        { kind: 'callout', variant: 'warning', title: '局限和坑', text: '要先登录' },
        { kind: 'table', title: '参数', rows: [['光线', 'golden hour']] },
        { kind: 'list', title: '步骤', items: ['拖进去', '等'] },
        { kind: 'code', title: '原文', text: 'a | b' },
        { kind: 'text', title: '详情', paras: [['h', '小标题'], ['quote', '一句话'], ['p', '一段']] },
      ],
      [['2026-10-18', '首次入库']],
    );
    expect(md).toBe(
      [
        '> [!warning] 局限和坑\n> 要先登录',
        '## 参数\n\n| 字段 | 内容 |\n| --- | --- |\n| 光线 | golden hour |',
        '## 步骤\n\n- 拖进去\n- 等',
        '## 原文\n\n```\na | b\n```',
        '## 详情\n\n### 小标题\n\n> 一句话\n\n一段',
        '## 认知时间线\n\n| 日期 | 变化 |\n| --- | --- |\n| 2026-10-18 | 首次入库 |',
      ].join('\n\n'),
    );
  });

  test('表里的竖线转义（不把一格拆成两格）', () => {
    expect(entryMd([{ kind: 'table', title: '对比', head: ['甲', '乙'], rows: [['a|b', 'c']] }], [])).toContain('| a\\|b | c |');
  });
});
