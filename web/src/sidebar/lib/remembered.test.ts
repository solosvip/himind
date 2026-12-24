import { describe, expect, it } from 'vitest';
import { remembered } from './remembered';

describe('记住开着哪几个', () => {
  it('记过的读回来', () => {
    expect([...remembered('["a","b"]')]).toEqual(['a', 'b']);
  });

  it('没记过、读出来的不对：当没记过', () => {
    for (const raw of [null, '', '{', '{"a":1}', '3', 'null']) expect([...remembered(raw)]).toEqual([]);
    expect([...remembered('["a",1,null]')]).toEqual(['a']);
  });
});
