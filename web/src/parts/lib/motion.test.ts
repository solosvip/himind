// 减少动态效果时动画换成只淡入淡出（DESIGN.md「动效」）
import { describe, expect, it } from 'vitest';
import { fadeOnly } from './motion';

describe('减少动态效果：位移换成淡入淡出', () => {
  it('从右边整块滑进来的（详情盖上来）：换成淡入', () => {
    expect(fadeOnly([{ transform: 'translateX(100%)' }, { transform: 'none' }])).toEqual([{ opacity: 0 }, { opacity: 1 }]);
  });

  it('往右滑出去的（关上盖着的详情）：换成淡出', () => {
    expect(fadeOnly([{ transform: 'none' }, { transform: 'translateX(100%)' }])).toEqual([{ opacity: 1 }, { opacity: 0 }]);
  });

  it('本来就带着透明度的（详情的字推进来、淡出）：照它写的透明度，去掉位移', () => {
    expect(fadeOnly([{ opacity: 0, transform: 'translateX(24px)' }, { opacity: 1, transform: 'none' }])).toEqual([{ opacity: 0 }, { opacity: 1 }]);
    expect(fadeOnly([{ opacity: 1 }, { opacity: 0, transform: 'translateX(16px)' }])).toEqual([{ opacity: 1 }, { opacity: 0 }]);
  });

  it('中间几帧不管，只看头尾', () => {
    expect(fadeOnly([{ transform: 'translateY(8px)' }, { transform: 'translateY(-2px)' }, { transform: 'none' }])).toEqual([{ opacity: 0 }, { opacity: 1 }]);
  });
});
