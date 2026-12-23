import { describe, expect, it } from 'vitest';
import { prose, proseLine } from './proseLines';

const flat = (text: string) => prose(text).map((lines) => lines.map((line) => line.mark + line.text));

describe('详情里的正文怎么排', () => {
  it('空行只当另起一段，几个空行、带空格的空行都一样（防：别人多敲几下回车，页面上一大片空白）', () => {
    expect(flat('第一段\n\n\n第二段\n  \n第三段')).toEqual([['第一段'], ['第二段'], ['第三段']]);
  });

  it('头尾的空行不算一段；单个换行还在同一段里', () => {
    expect(flat('\n\n上一行\n下一行\n')).toEqual([['上一行', '下一行']]);
  });

  it('字一个不改：记号、它后面的空格、网址都在（防：抄走的时候少了东西）', () => {
    const line = '1.  打开 https://example.com/a_b 看看';
    const { mark, text } = proseLine(line);
    expect(mark + text).toBe(line);
  });

  it.each([
    ['1. 先装好', '1. ', 'num'],
    ['2）再打开', '2）', 'num'],
    ['3、最后', '3、', 'num'],
    ['12. 第十二条', '12. ', 'wide'],
    ['① 圈起来的', '① ', 'wide'],
    ['1️⃣ 键帽', '1️⃣ ', 'wide'],
    ['✅ 做完了', '✅ ', 'wide'],
    ['👩‍💻 写代码的', '👩‍💻 ', 'wide'],
    ['- 一条', '- ', 'dot'],
    ['• 一条', '• ', 'dot'],
    ['→ 指过去', '→ ', 'dot'],
  ])('「%s」开头的是记号，换行后和字对齐', (line, mark, kind) => {
    expect(proseLine(line)).toMatchObject({ mark, kind });
  });

  it.each(['3.5 倍的速度', '-5 度', '->', '—— 某某说', '2026 年', '🎉', '*强调*', '普通一句话'])('「%s」不是记号（防：好好的一句话被拆开、缩进去）', (line) => {
    expect(proseLine(line)).toMatchObject({ mark: '', kind: null, text: line });
  });

  it('前面空着两格的记号是下一层；没有记号的一行，前面的空格不管（防：层次丢了，或者一句话莫名缩进去）', () => {
    expect(proseLine('  - 下一层')).toMatchObject({ mark: '- ', deep: true });
    expect(proseLine('\t1. 下一层')).toMatchObject({ mark: '1. ', deep: true });
    expect(proseLine('- 这一层').deep).toBe(false);
    expect(proseLine('　　首行空两格')).toMatchObject({ mark: '', text: '首行空两格', deep: false });
  });
});
