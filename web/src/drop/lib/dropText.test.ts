import { describe, expect, it } from 'vitest';
import type { AddSummary, LocalKind } from '../../bridge';
import { addedText, joinNames, keptBackText, refusedText, veilNote } from './dropText';

const kind = (label: string, name: string): LocalKind => ({ source: label, label, name, extensions: [] });
const file = (name: string, id = 1) => ({ id, source: 'video', name });
const summary = (patch: Partial<AddSummary>): AddSummary => ({
  type: 'added',
  added: [],
  existed: [],
  failed: [],
  unsupported: [],
  hints: [],
  cancelled: false,
  accepts: ['视频'],
  ...patch,
});

describe('蒙层和收不了时的话照能收哪几种写', () => {
  it('中英文之间空一格', () => {
    expect(joinNames(['视频'])).toBe('视频');
    expect(joinNames(['视频', '图片'])).toBe('视频和图片');
    expect(joinNames(['视频', 'PDF', 'MD'])).toBe('视频、PDF 和 MD');
    expect(joinNames(['视频', 'Word', '纯文本'])).toBe('视频、Word 和纯文本');
  });
  it('按那一栏分着说', () => {
    expect(veilNote([kind('视频', '视频')])).toBe('视频将添加到「视频」');
    expect(veilNote([kind('视频', '视频'), kind('文件', 'PDF'), kind('文件', 'MD')])).toBe('视频将添加到「视频」，PDF 和 MD 将添加到「文件」');
  });
  it('收不了的：一个写名字，几个写「等 N 个」，没有就不说', () => {
    expect(refusedText(['素材包.zip'], ['视频'])).toBe('「素材包.zip」无法添加：仅支持视频');
    expect(refusedText(['a.zip', 'b.png'], ['视频', 'PDF', 'MD'])).toBe('「a.zip」等 2 个无法添加：仅支持视频、PDF 和 MD');
    expect(refusedText(['a.zip'], ['PDF'])).toBe('「a.zip」无法添加：仅支持 PDF');
    expect(refusedText([], ['视频'])).toBeNull();
  });
});

describe('收完说的话', () => {
  it('新的、之前添加过的、两样都有', () => {
    expect(addedText(summary({ added: [file('a.mp4')] })).done).toBe('已添加「a.mp4」');
    expect(addedText(summary({ added: [file('a.mp4'), file('b.mp4', 2)] })).done).toBe('已添加 2 个文件');
    expect(addedText(summary({ existed: [file('a.mp4')] })).done).toBe('「a.mp4」此前已添加');
    expect(addedText(summary({ existed: [file('a.mp4'), file('b.mp4', 2)] })).done).toBe('这 2 个文件此前均已添加');
    expect(addedText(summary({ added: [file('a.mp4')], existed: [file('b.mp4', 2)] })).done).toBe('已添加 1 个文件，另有 1 个此前已添加');
  });
  it('开着自动读的：有新收的才说什么时候读进知识树', () => {
    expect(addedText(summary({ added: [file('很长很长的名字.md')] }), true).done).toBe('已添加，10 分钟后读进知识树');
    expect(addedText(summary({ added: [file('a.md'), file('b.md', 2)] }), true).done).toBe('已添加 2 个，10 分钟后读进知识树');
    // 别的各说一句，不挤在同一行
    const mixed = addedText(summary({ cancelled: true, added: [file('a.md')], existed: [file('b.md', 2)], hints: ['老的 .doc'] }), true);
    expect([mixed.done, ...mixed.hints]).toEqual(['已添加，10 分钟后读进知识树', '「b.md」此前已添加', '其余文件已取消添加', '老的 .doc']);
    expect(addedText(summary({ existed: [file('a.md')] }), true).done).toBe('「a.md」此前已添加');
    expect(addedText(summary({ cancelled: true }), true).done).toBe('已取消添加');
    expect(addedText(summary({ unsupported: ['x.zip'] }), true).done).toBeNull();
    expect(keptBackText([file('a.md')])).toBe('「a.md」');
    expect(keptBackText([file('a.md'), file('b.md', 2)])).toBe(' 2 个文件');
  });
  it('没成的写原因，取消了的说一声', () => {
    const failed = [{ name: 'c.mp4', reason: '磁盘空间不足' }];
    expect(addedText(summary({ failed })).failed).toBe('「c.mp4」添加失败：磁盘空间不足');
    expect(addedText(summary({ failed: [...failed, ...failed] })).failed).toBe('「c.mp4」等 2 个添加失败：磁盘空间不足');
    expect(addedText(summary({ cancelled: true })).done).toBe('已取消添加');
    expect(addedText(summary({ cancelled: true, added: [file('a.mp4')] })).done).toBe('已取消添加；已添加「a.mp4」');
    expect(addedText(summary({ unsupported: ['x.zip'] })).done).toBeNull();
    // 老的 .doc 单独说一句；和别的收不了的混着时，各说各的
    const mixed = addedText(summary({ unsupported: ['x.zip'], hints: ['不支持旧版 .doc 格式，请用 Word 另存为 .docx 后重新添加'] }));
    expect([mixed.refused, ...mixed.hints]).toEqual(['「x.zip」无法添加：仅支持视频', '不支持旧版 .doc 格式，请用 Word 另存为 .docx 后重新添加']);
  });
});
