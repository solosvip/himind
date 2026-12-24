import { describe, expect, it } from 'vitest';
import { fromDraft, placedAfter, toDraft } from './edits';

describe('改段落时的出处记号', () => {
  it('编辑框里换成〔1〕〔2〕，同一处用同一个号，存回去和原来一样', () => {
    const stored = '**先磨细。** 流得太快只剩酸。[^s1] 一次拧一格。[^s2] 再尝一杯。[^s1]';
    const draft = toDraft(stored);
    expect(draft.text).toBe('**先磨细。** 流得太快只剩酸。〔1〕 一次拧一格。〔2〕 再尝一杯。〔1〕');
    expect(fromDraft(draft.text, draft.refs)).toBe(stored);
  });

  it('删掉一个记号就少指一句；编号对不上的当普通字', () => {
    expect(fromDraft('水温提高。〔2〕价格〔9〕元', ['s1', 's2'])).toBe('水温提高。[^s2]价格〔9〕元');
  });
});

describe('加一段排到指定那段后面', () => {
  const list = ['a', 'b', 'c', 'new'].map((id) => ({ id }) as never);
  it('插在 current 后面，别的先后不动', () => {
    expect(placedAfter(list, 'a', 'new')).toEqual(['a', 'new', 'b', 'c']);
    expect(placedAfter(list, 'c', 'new')).toEqual(['a', 'b', 'c', 'new']);
  });
});
