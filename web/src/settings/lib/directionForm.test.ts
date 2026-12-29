import { describe, expect, it } from 'vitest';
import type { Direction } from '../../bridge';
import { changesOf, formOf, missing, splitWords } from './directionForm';

const words = [{ name: '用途', items: ['出图', '做视频'] }];
const stored: Direction = {
  id: 'd0000000002', name: '提示词', icon: 'sparkles', when: '给了一段能拿去用的话', use: 'copy', group: '用途', on: true, preset: true,
  settles: false, builtin: true, edited: null, version: 'a1', body: '原样抄下来。\n', whenNot: null, blanks: null, entries: 3, outdated: 0, ideas: null,
  onTree: false, label: null,
};
const before = formOf(stored, words);

describe('管理拆解方向', () => {
  it('打开时照存着的填：词表是分组那一张，用顿号连着', () => {
    expect(before.words).toBe('出图、做视频');
    expect(before.whenNot).toBe('');
  });

  it('什么都没改：一样都不发（防：说明末尾的换行被当成改过）', () => {
    expect(changesOf(stored.id, before, before, words)).toEqual([]);
  });

  it('只发改过的，名称排第一个（重名时别的都还没动）', () => {
    const now = { ...before, body: '只抄能直接用的那一段', name: ' 好用的话 ', settles: true };
    expect(changesOf(stored.id, before, now, words)).toEqual([
      { op: 'edit', id: stored.id, field: 'name', text: '好用的话' },
      { op: 'edit', id: stored.id, field: 'settles', on: true },
      { op: 'edit', id: stored.id, field: 'body', text: '只抄能直接用的那一段' },
    ]);
  });

  it('词表改了发给词表那一处，不是这个方向；换行、多打的顿号不算词', () => {
    const now = { ...before, words: '出图、、做视频\n改文章' };
    expect(changesOf(stored.id, before, now, words)).toEqual([{ op: 'edit', id: 'words', field: '用途', text: '出图、做视频、改文章' }]);
    expect(splitWords(' 出图 、\n')).toEqual(['出图']);
  });

  it('改成不分组：只发分组，不动词表', () => {
    const now = { ...before, group: '', words: '' };
    expect(changesOf(stored.id, before, now, words)).toEqual([{ op: 'edit', id: stored.id, field: 'group', text: '' }]);
  });

  it('要用户填的那几格照它自己的名字发', () => {
    const asked = formOf({ ...stored, group: null, blanks: [{ name: '写给谁看', text: null }] }, words);
    expect(changesOf(stored.id, asked, { ...asked, blanks: { 写给谁看: '新手' } }, words)).toEqual([
      { op: 'edit', id: stored.id, field: '写给谁看', text: '新手' },
    ]);
  });

  it('名称、说明没写：先说缺哪样', () => {
    const empty = formOf(null, words);
    expect(missing(empty)).toBe('请填写名称');
    expect(missing({ ...empty, name: '读书笔记' })).toBe('请填写说明');
    expect(missing({ ...empty, name: '读书笔记', body: '记要点' })).toBeNull();
  });
});
