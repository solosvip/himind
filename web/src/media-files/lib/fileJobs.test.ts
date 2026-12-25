import { describe, expect, it } from 'vitest';
import { removedText } from './fileJobs';

describe('删除已下载的，提示条怎么说', () => {
  it('平时说改回从原网站看；Instagram 的说原地址失效后看不到（防：照平时那句信了，几天后图没了，原网站也看不了）', () => {
    expect(removedText({ files: 3, bytes: 4_404_019 })).toBe('已删除 3 个文件（4.4 MB），改为从原网站查看');
    expect(removedText({ files: 1, bytes: 1_468_006 }, '图片')).toBe('已删除已下载的图片（1.5 MB），改为从原网站查看');
    expect(removedText({ files: 1, bytes: 1_468_006, expires: true }, '图片')).toBe('已删除已下载的图片（1.5 MB），原地址失效后将无法查看');
  });
});
