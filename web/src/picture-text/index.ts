// 图片识别：正文下面「图片文字」那一行——还没认过的是一颗「识别 N 张图」，认好了写几张、多少字，点开的卡片一张图一段字。
// 图上右键那一项（识别这一张、认过的复制）也在这里。认好的字跟着详情里那张图走（DetailMedium.words），叫后台认走 shell.transcribe.pictures。
export { usePictureTexts } from './lib/usePictureTexts';
export type { PictureText } from './lib/look';
export { pictureEntries } from './lib/pictureEntries';
