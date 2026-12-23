import { describe, expect, it } from 'vitest';
import { PENDING_NOTE, pendingTitle } from './pendingText';

describe('待补全的写法', () => {
  it('认得账号写 @账号，不认得（链接里没有账号）写「X 推文」，不空着', () => {
    expect(pendingTitle('amu_tools')).toBe('@amu_tools');
    expect(pendingTitle('')).toBe('X 推文');
  });

  it('说明以「待补全」开头，告诉人下一步怎么做', () => {
    expect(PENDING_NOTE.startsWith('待补全：')).toBe(true);
    expect(PENDING_NOTE).toContain('插件保存一次');
  });
});
