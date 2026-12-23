// 设、改备份密码的窗口下面那行「还差什么」（第 1 段第 27 张、第 30 张工单）：不用点了才知道为什么点不了。
import { describe, expect, test } from 'vitest';
import { changeMissing, missing } from './PasswordSheet';

describe('还差什么', () => {
  test('设密码：太短、第二遍没输或不一样、没勾抄下来，都齐了是 null', () => {
    expect(missing('short', '', false)).toBe('密码至少需要 8 个字符');
    expect(missing('correct horse', '', false)).toBe('请再次输入密码以确认');
    expect(missing('correct horse', 'correct', false)).toBe('两次输入的密码不一致');
    expect(missing('correct horse', 'correct horse', false)).toBe('记下密码后，请勾选上方的确认项');
    expect(missing('correct horse', 'correct horse', true)).toBeNull();
  });

  test('改密码：先输旧密码；新密码太短说「新密码」；和旧的一样说出来（防：改了个寂寞）', () => {
    expect(changeMissing('', 'brand new horse', 'brand new horse', true)).toBe('请先输入当前的备份密码');
    expect(changeMissing('correct horse', 'short', '', false)).toBe('新密码至少需要 8 个字符');
    expect(changeMissing('correct horse', 'correct horse', 'correct horse', true)).toBe('新密码不能与旧密码相同');
    expect(changeMissing('correct horse', 'brand new horse', 'brand new', true)).toBe('两次输入的密码不一致');
    expect(changeMissing('correct horse', 'brand new horse', 'brand new horse', true)).toBeNull();
  });
});
