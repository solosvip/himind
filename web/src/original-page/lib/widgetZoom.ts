// 微信的小部件在 himind 里缩多少（公众号这条线第 03 张，2026-12-03 和用户定）：视频播放器、视频号卡片这些的尺寸
// 是微信的程序按存的时候的宽度算死的（写在样式里的像素宽）。现在的地方比写死的宽度窄，整个小部件照存的时候的宽度等比缩小，
// 像图片一样；没有写死宽度、本来就跟着宽度排的（直播预告、音乐、商品卡）不动；地方够就不放大。
// 框里那一小段（frame.ts）用它；只在这一处算，检查（widgetZoom.test.ts）对着它。

export interface WidgetSize {
  /** 插件存的时候量的小部件宽度（data-himind-width） */
  saved: number;
  /** 现在小部件能占的宽度（外面那一层去掉左右留白） */
  available: number;
  /** 小部件里写死的最宽的像素宽度（它自己、里面、隐藏层里的样式）；没有写死的是 0 */
  fixed: number;
}

/** 缩放比例：1 是不缩；四舍五入到千分之一，免得每次量出来差一点点就重排 */
export function widgetZoom({ saved, available, fixed }: WidgetSize): number {
  if (!(saved > 0) || !(available > 0) || fixed <= available + 0.5) return 1;
  return Math.min(1, Math.round((available / saved) * 1000) / 1000);
}
