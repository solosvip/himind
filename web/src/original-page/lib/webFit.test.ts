import { describe, expect, it } from 'vitest';
import { floatingPlace, frameNeeds, widthAsker } from './webFit';

describe('普通网页的原版在框里怎么摆', () => {
  it('放得下的不用另说多宽，差几个像素的不算', () => {
    expect(frameNeeds([{ left: 0, right: 680 }, { left: 20, right: 684 }], 680)).toBe(0);
  });
  it('比框宽的说要多宽', () => {
    expect(frameNeeds([{ left: 0, right: 680 }, { left: 0, right: 1000.4 }], 680)).toBe(1001);
  });
  it('整个藏在右边外面的不算', () => {
    expect(frameNeeds([{ left: 0, right: 680 }, { left: 680, right: 980 }], 680)).toBe(0);
  });
  it('一长条轮播那么宽的，最多照框的两倍半排', () => {
    expect(frameNeeds([{ left: 0, right: 9000 }], 680)).toBe(1700);
  });
  it('排宽了就放得下的，一直照那么宽；排宽了还差一样多的（它总要伸出去一截），收回来不再要', () => {
    const page = widthAsker();
    expect(page(1280, 680)).toBe(1280);
    expect(page(0, 1280)).toBe(1280);
    const loop = widthAsker();
    expect(loop(695, 680)).toBe(695);
    expect(loop(710, 695)).toBe(0);
    expect(loop(695, 680)).toBe(0);
  });
  it('详情正在变窄、还没照要的排宽就又量了一回：接着要（防：铺满再退回分栏，老网站切掉半边）', () => {
    const page = widthAsker();
    expect(page(1100, 900)).toBe(1100);
    expect(page(1100, 850)).toBe(1100);
    expect(page(1100, 680)).toBe(1100);
    expect(page(0, 1100)).toBe(1100);
  });
});

describe('钉在屏幕上的东西放哪', () => {
  const at = { top: 0, bottom: 56, width: 680, height: 56, screen: 900, across: 680, above: true, share: 0.01 };
  it('顶栏、角上的小按钮照第一屏定住', () => {
    expect(floatingPlace(at)).toBe('pinned');
    expect(floatingPlace({ ...at, top: 800, bottom: 840, width: 40, height: 40 })).toBe('pinned');
  });
  it('横贯屏幕的底栏挪到整页最后', () => {
    expect(floatingPlace({ ...at, top: 730, bottom: 900, height: 170 })).toBe('end');
  });
  it('盖住整屏的弹窗收掉；字占了大半的是网页自己的内容，垫在底下的是背景，都不收', () => {
    const cover = { ...at, bottom: 900, height: 900 };
    expect(floatingPlace(cover)).toBe('gone');
    expect(floatingPlace({ ...cover, share: 0.9 })).toBe('pinned');
    expect(floatingPlace({ ...cover, above: false })).toBe('pinned');
  });
  it('藏在屏幕外面的接着藏', () => {
    expect(floatingPlace({ ...at, top: 900, bottom: 1070, height: 170 })).toBe('hidden');
    expect(floatingPlace({ ...at, top: -60, bottom: -4 })).toBe('hidden');
  });
});
