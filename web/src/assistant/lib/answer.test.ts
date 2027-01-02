import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import type { AssistantDeed, AssistantRef } from '../../bridge';
import { batchRef, copiedAnswer, doingText, endText, isCopied, plainAnswer, readAnswer, soleUndo } from './answer';

const ref = (key: string, title = key): AssistantRef => ({ key, kind: 'item', title, id: 1, author: null, source: 'x' });
const text = (words: string) => ({ kind: 'text', text: words });

describe('助手答的一段话怎么排', () => {
  test('记号换成小数字，指着的几样照先后另列；同一样指两回是同一个数字', () => {
    const { parts, cited, numbered } = readAnswer({
      answer: '甲说能折[[x/2|能折]]，乙说不能[[x/1]]。\n甲后来又说过一回[[x/2|又折]]。', refs: [ref('x/1'), ref('x/2')],
    });
    expect(parts).toEqual([
      { kind: 'say', bits: [text('甲说能折'), { kind: 'cite', n: 1, quote: '能折' }, text('，乙说不能'), { kind: 'cite', n: 2, quote: undefined }, text('。')] },
      { kind: 'say', bits: [text('甲后来又说过一回'), { kind: 'cite', n: 1, quote: '又折' }, text('。')] },
    ]);
    expect(cited.map((one) => [one.ref.key, one.quote])).toEqual([['x/2', '能折'], ['x/1', undefined]]);
    expect(numbered).toBe(true);
  });

  test('从头到尾只指着一处的不露数字；后来删了的，记号不露出来', () => {
    expect(readAnswer({ answer: '是这条[[x/1|原话]]。', refs: [ref('x/1')] }).numbered).toBe(false);
    const gone = readAnswer({ answer: '是这条[[x/9|原话]]。', refs: [] });
    expect(gone.parts).toEqual([{ kind: 'say', bits: [text('是这条'), text('。')] }]);
    expect(gone.cited).toEqual([]);
  });

  test('去掉记号也读得通：冒号后面直接是记号的，露出那句原话、那个名字；前后都收了句的只留一个句号（防：「他说别天天浇水：。」）', () => {
    const plain = (answer: string, refs: AssistantRef[] = []) => plainAnswer({ answer, refs });
    expect(plain('他说：[[x/1|苗期别天天「泡」着]]。后来又试了一回。')).toBe('他说：「苗期别天天『泡』着」。后来又试了一回。');
    expect(plain('原话是「先画影子。」[[x/1|先画影子]]。\n别的没有。')).toBe('原话是「先画影子。」 别的没有。');
    expect(plain('归在两处：[[n1]]、[[n2]]。', [ref('n1', '浇水'), ref('n2', '土')])).toBe('归在两处：「浇水」、「土」。');
    const { parts } = readAnswer({ answer: '甲说：[[x/1|能折]]；乙说不能[[x/2|不能折]]。', refs: [ref('x/1'), ref('x/2')] });
    const bits = [text('甲说：「能折」'), { kind: 'cite', n: 1, quote: '能折' }, text('；乙说不能'), { kind: 'cite', n: 2, quote: '不能折' }, text('。')];
    expect(parts[0]).toEqual({ kind: 'say', bits });
  });

  test('原话里有竖线、单个括号也认；代码里的 [[ 不当记号', () => {
    const { cited } = readAnswer({ answer: '见[[x/1|a|b [c] d]]', refs: [ref('x/1')] });
    expect(cited[0]?.quote).toBe('a|b [c] d');
    expect(plainAnswer({ answer: '数组写成 [[1, 2],\n[3]]', refs: [] })).toContain('[[1, 2],');
  });

  test('一行一个的几点收成一组，空一行另起一组；3.5 开头的不是第 3 点；标题、粗体的记号不露，字加粗', () => {
    const { parts } = readAnswer({ answer: '## 两点\n- 一\n- **二**\n\n1. 甲\n2、乙\n3.5 倍', refs: [] });
    expect(parts).toEqual([
      { kind: 'say', bits: [{ kind: 'text', text: '两点', strong: true }] },
      { kind: 'points', ordered: false, points: [[text('一')], [{ kind: 'text', text: '二', strong: true }]] },
      { kind: 'points', ordered: true, points: [[text('甲')], [text('乙')]] },
      { kind: 'say', bits: [text('3.5 倍')] },
    ]);
  });

  test('框收着时那一行：去掉记号，几行并成一行；停下、没答成说清楚；在做哪一步写得出在找什么', () => {
    const [done, failed, running] = samples.assistantTalk.lines;
    expect(endText({ ...done!, state: 'done', problem: null, refs: [] })).toBe('是编的画师发的这条，知识库里也有；网上查到的一样。');
    expect(endText({ ...failed!, state: 'failed', problem: failed!.problem!, refs: [] })).toBe('余额不足');
    expect(endText({ state: 'stopped', answer: '写了一半', problem: null, refs: [] })).toBe('已停止');
    expect(plainAnswer({ answer: '先说结论：\n- 一\n- 二', refs: [] })).toBe('先说结论： 一 二');
    expect(doingText({ doing: { kind: 'read', what: running!.doing!.what, report: null } })).toBe('正在阅读「纸船遇见纸鲸」');
    expect(doingText({ doing: null })).toBe('正在回答');
    expect(doingText({ doing: { kind: 'web', what: '纸船 下水', report: null } })).toBe('正在上网搜索「纸船 下水」');
    expect(doingText({ doing: { kind: 'revise', what: '纸船怎么折', report: 4 } })).toBe('正在修改报告');
    expect(doingText({ doing: { kind: 'picture', what: '3 / 8', report: null } })).toBe('正在识别图片文字（3 / 8）');
    expect(doingText({ doing: { kind: 'speech', what: null, report: null } })).toBe('正在将视频转为文字');
    expect(endText({ state: 'done', answer: '改好了这一段。', problem: null, refs: [], undo: 'can' })).toBe('改好了这一段。');
    expect(endText({ state: 'done', answer: '改好了这一段。', problem: null, refs: [], undo: 'done' })).toBe('已撤销修改');
  });

  test('写好的稿子：框起来的 ``` 不露；拷出去的分段、分点照旧，不带记号、星号、井号，标点前面不剩空格；话长的才有「复制」', () => {
    const answer = '```\n## 纸船下水\n**三只**都漂走了 [[x/1|漂走了]]。\n\n\n\n- 纸要厚 [[x/1]]\n- 底要平\n```', line = { answer, refs: [ref('x/1')] };
    expect(readAnswer(line).parts.map((one) => one.kind)).toEqual(['say', 'say', 'points']);
    expect(copiedAnswer(line)).toBe('纸船下水\n三只都漂走了。\n\n- 纸要厚\n- 底要平');
    expect(plainAnswer(line)).not.toContain('```');
    expect(isCopied({ state: 'done', answer: '改好了。[[x/1|' + '很长的一句原话'.repeat(20) + ']]' }), '话短，只是抄的原话长').toBe(false);
    expect(isCopied({ state: 'done', answer: '一段稿子。'.repeat(20) })).toBe(true);
    expect(isCopied({ state: 'running', answer: '一段稿子。'.repeat(20) }), '还没写完').toBe(false);
  });

  test('改了收藏、分类的：在归类写看到第几条；做到一半的说改好了几处，话长的只写改好了几处（后面还有一颗「撤销」）', () => {
    expect(doingText({ doing: { kind: 'sort', what: '整理尚未归类的', report: null, sort: { edit: 7, seen: 24, total: 159 } } })).toBe('正在整理，看了 24 / 159 条');
    const edit = { id: 7, kind: 'sort' as const, title: '整理尚未归类的', state: 'done' as const, said: null, beganAt: new Date(0), done: 23, undone: 0, unsure: 4 };
    const line = { state: 'done' as const, answer: '标好了。', problem: null, refs: [], undo: 'can' as const, edit };
    expect(endText(line)).toBe('标好了。');
    expect(endText({ ...line, answer: '没分类的 27 条，放好了 23 条；4 条拿不准，没有动。' })).toBe('改好了 23 处');
    expect(endText({ ...line, state: 'stopped' })).toBe('已停止，已改好 23 处');
    const notes = [1, 2].map((row) => ({ row, title: '纸船', text: '放影像' }));
    expect(endText({ ...line, notes, edit: { ...edit, done: 3 } }), '新建的那一类空了跟着撤，不算他标注的').toBe('照标注改好了 2 处');
    expect(endText({ ...line, notes, answer: '没有看懂。', undo: null, edit: { ...edit, done: 0 } })).toBe('没有看懂。');
    expect(endText({ ...line, state: 'failed', problem: '余额不足。' })).toBe('余额不足，已改好 23 处');
    expect(endText({ ...line, state: 'stopped', edit: { ...edit, done: 0 } }), '一处都没改成').toBe('已停止');
    expect(batchRef(edit)).toMatchObject({ key: 'b7', kind: 'edit', id: 7, title: '整理尚未归类的' });
  });

  test('替他点的：在处理哪一样；框收着时，等他点的写有几项，只有一样撤得了的能当场撤（防：不展开就不知道还要点一下）', () => {
    expect(doingText({ doing: { kind: 'act', what: '清空废纸篓', report: null } })).toBe('正在处理「清空废纸篓」');
    const deed = (state: AssistantDeed['state'], undoable = false, title = '改图片质量：80'): AssistantDeed =>
      ({ id: title.length, title, detail: null, state, problem: null, undoable });
    const line = (deeds: AssistantDeed[], answer = '好了。') => ({ state: 'done' as const, answer, problem: null, refs: [], undo: null, deeds });
    expect(endText(line([deed('waiting'), deed('done')], '备好了，点「执行」就清空。'))).toBe('1 项操作待确认');
    expect([endText(line([deed('done', true)])), endText(line([deed('undone')]))]).toEqual(['好了。', '已撤销修改']);
    expect(endText(line([deed('done', true)], '以后下载的图片会存得更清楚，也更占地方。')), '后面还有一颗「撤销」，长话写不下').toBe('改图片质量：80');
    expect(endText(line([deed('done')], '以后下载的图片会存得更清楚，也更占地方。'))).toBe('以后下载的图片会存得更清楚，也更占地方。');
    expect(soleUndo(line([deed('done', true), deed('done')]))?.title).toBe('改图片质量：80');
    expect(soleUndo(line([deed('done', true), deed('done', true, '改外观')])), '两样都能撤，收着时不知道撤哪样').toBeNull();
    expect(soleUndo({ ...line([deed('done', true)]), undo: 'can' }), '还改过收藏的，先管那一批').toBeNull();
  });
});
