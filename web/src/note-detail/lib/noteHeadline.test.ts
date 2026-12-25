import { describe, expect, it } from 'vitest';
import { noteHeadline } from './noteHeadline';

describe('noteHeadline', () => {
  it('没起标题的不写大标题：列表里的标题就是正文，分行不一样也算同一段（防：同一段字写两遍）', () => {
    expect(noteHeadline('今晚看得见土星环\n别忘了带椅子', '今晚看得见土星环\n别忘了带椅子')).toBeNull();
    expect(noteHeadline('今晚看得见土星环 别忘了带椅子', '今晚看得见土星环\n别忘了带椅子')).toBeNull();
  });
  it('起了标题的照写，正文头几个字和标题一样也写（防：「周末」这种短标题被当成正文吃掉）', () => {
    expect(noteHeadline('周末', '周末去看海。')).toBe('周末');
    expect(noteHeadline('周末', '')).toBe('周末');
  });
  it('正文还没要到：一行的先写上，长的、分了行的等一等（防：一整段正文先放大了闪一下）', () => {
    expect(noteHeadline('做一只小凳子', null)).toBe('做一只小凳子');
    expect(noteHeadline('很'.repeat(41), null)).toBeNull();
    expect(noteHeadline('第一行\n第二行', null)).toBeNull();
  });
});
