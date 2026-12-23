// 设置里写的大小（资料库占多少、一张图约多大）怎么写在 shared 的 sizeText（详情里视频每一档约多大也用它），这里只管图片清晰度那句。
// 图片清晰度那句（规格用户故事 16）：拖到哪一档写「约为原图的 15%」。比的是原图，不和哪一档比——
// 「约是默认那档的 2.72 倍」用户读成比原图还大（2026-11-18）。每档约是原图的几分之几是后台量好的一张表（app/Sources/Agent/Images/ImageSizes.swift）。
import type { Settings } from '../../bridge';

/** 这一档存出来约是原图的几分之几（后台的表从 imageQualityMin 排起） */
export function qualityRatio(settings: Settings, quality: number): number {
  const index = Math.min(Math.max(quality, settings.imageQualityMin), settings.imageQualityMax) - settings.imageQualityMin;
  return settings.imageRatios[index] ?? 0;
}

/** 滑块下面那句：「约为原图的 15%」。取整到 5%：本来就是个大概（同一档不同的图差好几倍），写 16% 像是算得很准 */
export function estimateText(settings: Settings, quality: number): string {
  const percent = Math.max(5, Math.round((qualityRatio(settings, quality) * 100) / 5) * 5);
  return `约为原图的 ${percent}%`;
}
