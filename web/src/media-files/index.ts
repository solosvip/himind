// 单独下载、删除已下载的、导出（.scratch/下载与导出）：下载＝存进资料库；导出＝存到电脑上的其他位置，资料库一点不改。
// 整条、几条的菜单在各处只写这一份（列表的「更多」、右键、详情工具栏的「更多」）；一张图、一个视频的（看大图、图上和视频上的右键、播放器「⋯」）
// 也在这里写下载、删除那几项，导出那一项由看图、播放的地方给。问后台、提示条也在这里。导出放哪（设置里定的文件夹、每次询问）、
// 导出这件活（整条收藏、一个视频的一档：进度、取消、导完说一句）也在这里。
// 只在备份里的图片、视频「从备份恢复」（备份整理第 10 张）：详情里替换图上那一行、右键菜单那一项也在这里。
// 对外只有这一个入口。
export { imageFileEntries, itemFileEntries, kindsText, videoFileEntries, videoRemoveEntries, type Originals } from './lib/menus';
export { exportTiers } from './lib/exportTiers';
export type { ItemFileRun, OneFileRun } from './lib/menus';
export { downloadItems, filesOf, guessFiles, removeItemFiles } from './lib/itemFiles';
export { downloadFile, fileState, removeFile, useFileState } from './lib/oneFile';
export type { FileState, OneFile } from './lib/oneFile';
export { fellBackText, folderName, folderPath, placeExport, placeName } from './lib/exportPlace';
export { setExportSetting, startExportPlace, useExportSetting } from './lib/exportPlace';
export { askTools } from './lib/askTools';
export { cancelExport, exportItems, exportVideo, startExportJob, useExportJob } from './lib/exportJob';
export { holdBackup, restoreEntries, startRestore, useHeldBackup } from './lib/restore';
export { restorable } from './lib/restoreLook';
export { RestoreAction } from './lib/RestoreAction';
