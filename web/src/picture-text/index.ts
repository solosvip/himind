// 图片识别：正文下面「图片文字」那一行——还没认过的是一颗「识别 N 张图片」，认好了写几张、多少字，点开的卡片一张图一段字。
// 图上右键那一项（识别这一张、认过的复制）也在这里。各张图认到哪了只认后台那一份名单（pictureStore.ts），每个来源的详情都一样。
export { pictureEntries, readAlready } from './lib/pictureEntries';
export { showPicture, useShownPicture } from './lib/showPicture';
export { usePictureTexts } from './lib/usePictureTexts';
