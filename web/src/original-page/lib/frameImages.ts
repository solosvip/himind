// 原版里哪几张图能看大图（公众号这条线第 03 张，DESIGN.md「看大图」）：只给框里那一段（frame.ts）用，它单独打包，这里不引用窗口那边的文件。
// 正文里显示出来至少 VIEW_MIN × VIEW_MIN 的图才算（小图标、分隔线、表情不算）；带链接的（点了去链接）、
// 微信小部件里的（点了去原文）不算；只算存进资料库的（原版旁边「图片」文件夹里的），只记了原地址、还没下载的先不算。

/** 显示出来至少这么宽、这么高（像素）才算正文里的图 */
export const VIEW_MIN = 80;

export interface ImageFacts {
  /** 原版旁边「图片」文件夹里存下的 */
  local: boolean;
  /** 在链接里 */
  linked: boolean;
  /** 在微信的小部件里 */
  inWidget: boolean;
  /** 显示出来多大 */
  width: number;
  height: number;
}

export const viewable = (image: ImageFacts) =>
  image.local && !image.linked && !image.inWidget && image.width >= VIEW_MIN && image.height >= VIEW_MIN;
