import { describe, expect, it } from 'vitest';
import { weaveLines, type Sentence } from './weaveLines';

const say = (top: number, right: number, topic?: number): Sentence => ({ left: 300, top, height: 36, right, end: { x: right, y: top + 18 }, topic });

describe('知识点那一页的线', () => {
  it('主题站在它那几句中间，两个挤到一起时下面那个让开（防名字叠在一起）', () => {
    const woven = weaveLines({ seed: { x: 200, y: 10 }, says: [say(0, 500, 0), say(40, 500, 1)], topics: [60, 60], leafX: 900, lineHeight: 28 });
    expect(woven.tops[0]).toBe(30);
    expect(woven.tops[1]).toBe(30 + 30 + 8 + 30);
    expect(woven.bottom).toBe(woven.tops[1]! + 30);
  });
  it('往下走的线从中间那句更长的字后面才弯（防线从字上划过去）', () => {
    const woven = weaveLines({ seed: { x: 200, y: 10 }, says: [say(0, 400, 0), say(40, 700), say(80, 400, 0)], topics: [22], leafX: 900, lineHeight: 28 });
    const first = woven.paths.find((one) => one.say === 0 && one.topic === 0)!;
    expect(first.d).toContain('L714 18');
  });
  it('句子下面还写着更长的原话，也从原话后面才弯（防：线从原话的字上划过去）', () => {
    const quoted = (one: Sentence): Sentence => ({ ...one, under: [{ top: one.top + 42, height: 48, right: 760 }] });
    const says = [quoted(say(0, 400, 0)), quoted(say(110, 420, 0))];
    const woven = weaveLines({ seed: { x: 200, y: 10 }, says, topics: [22], leafX: 900, lineHeight: 28 });
    // 主题站在两句中间：上面那句往下走，要过自己的原话；下面那句往上走，也要过上面那句的原话
    expect(woven.paths.filter((one) => one.topic === 0).map((one) => one.d.match(/L(\S+) /)![1])).toEqual(['774', '774']);
  });
  it('没进主题的那句只从点牵过去，不往右牵', () => {
    const woven = weaveLines({ seed: { x: 200, y: 10 }, says: [say(0, 400)], topics: [], leafX: 900, lineHeight: 28 });
    expect(woven.paths).toHaveLength(1);
    expect(woven.paths[0]!.topic).toBeUndefined();
  });
});
