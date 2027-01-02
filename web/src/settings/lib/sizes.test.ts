import { describe, expect, it } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import type { Settings } from '../../bridge';
import { estimateText, qualityRatio } from './sizes';

const settings: Settings = { imageQuality: 80, imageQualityMin: 70, imageQualityMax: 95, imageRatios: samples.settings.image_ratios, paper: 'white', paperAlpha: {},
  mediaDownload: { enabled: true, images: ['x'], videos: ['x'] }, mediaSources: [{ id: 'x', images: true, videos: false }], advanced: false, shortcuts: {},
  exportAsk: false, exportFolder: '', wechatLook: 'rows', wechatAutoSave: false, inboxTweetAutoSave: false, xhsAutoSave: false,
  douyinAutoSave: false, redditAutoSave: false, youtubeAutoSave: false, biliAutoSave: false, insAutoSave: false,
  webDot: true, webDotHidden: [], photoFiling: true,
  automatic: { filing: true, intros: true, prompts: true, check: true, drill: true, web: true, pictures: true } };

describe('图片清晰度：约为原图的多少', () => {
  it('和原图比，取整到 5%', () => {
    // 防：又写成和某一档比（「约是默认那档的 2.72 倍」），用户读成比原图还大
    expect(estimateText(settings, 70)).toBe('约为原图的 10%');
    expect(estimateText(settings, 80)).toBe('约为原图的 15%');
    expect(estimateText(settings, 90)).toBe('约为原图的 30%');
    expect(estimateText(settings, 95)).toBe('约为原图的 55%');
  });

  it('越往高清越大：一档比一档不小，最高那档也不到原图（拖滑块时数字不倒着走）', () => {
    const shares = Array.from({ length: 26 }, (_, i) => qualityRatio(settings, 70 + i));
    expect(shares.every((share, i) => i === 0 || share >= (shares[i - 1] ?? 0))).toBe(true);
    expect(shares.every((share) => share > 0 && share < 1)).toBe(true);
  });

  it('滑块出了两头按两头算', () => {
    expect(estimateText(settings, 60)).toBe(estimateText(settings, 70));
    expect(estimateText(settings, 99)).toBe(estimateText(settings, 95));
  });
});
