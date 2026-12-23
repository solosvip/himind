import { describe, expect, it } from 'vitest';
import { detailLost, fromSite, listLost } from './lost';

describe('原网站拿不到时的替换图', () => {
  it('只有不在本机的才备着替换图：本机的打不开照旧是浅灰底（防：本机图偶尔没读出来，说成原网站拿不到了）', () => {
    expect(detailLost({ kind: 'image', state: 'remote' })).toBe('原图已不可访问');
    expect(detailLost({ kind: 'clip', state: 'gone' })).toBe('原图已不可访问');
    for (const state of ['done', 'pending', 'failed'] as const) expect(detailLost({ kind: 'image', state })).toBeUndefined();
    expect(listLost({ kind: 'image', width: 1, height: 1, thumb: null, gone: true })).toBe('原图已不可访问');
    expect(listLost({ kind: 'image', width: 1, height: 1, thumb: 'https://pbs.twimg.com/media/a.jpg?name=small' })).toBe('原图已不可访问');
    expect(listLost({ kind: 'image', width: 1, height: 1, thumb: 'himind://files/thumb/7/1.webp?v=1' })).toBeUndefined();
    expect(listLost({ kind: 'image', width: 1, height: 1, thumb: null })).toBeUndefined();
  });

  it('认得出原网站的地址', () => {
    expect(fromSite('http://127.0.0.1:8000/photo/1x1.jpg')).toBe(true);
    expect(fromSite('himind://files/item/7/1.webp')).toBe(false);
    expect(fromSite(null)).toBe(false);
  });
});
