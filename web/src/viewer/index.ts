// 看大图（第 1 段第 20 张工单）对外只有这一个入口：
// 页面根上挂一次 <ImageViewer shell={shell} />；详情里点图时 viewPost(post, 第几张, 点的那一块) 打开，canView 说哪几张能点。
// 推文里的长文点图是 viewArticle(post, 点的那张, 点的那一块)：封面和插图算一组（待定第 42 张）。
// 不是推文的（小红书、Instagram 的轮播，第 32 张工单）直接给一组图 viewImages(图, 第几张, 点的那一块)，存图的名字照 saveName 起。
// 详情里图上点右键多的几项（看大图、下载、导出、删除已下载的，待定第 48 张、下载与导出第 03 张）：推文的 postImageEntries、长文的 articleImageEntries、
// 一组图的 imageEntries；推文、长文的再给详情开着的那一条收藏的编号，认得出是资料库里哪个文件，才有下载、删除。
export { ImageViewer } from './lib/ImageViewer';
export { canView, saveName } from './lib/viewerModel';
export type { ViewFromPlace, ViewImage } from './lib/viewerModel';
export { closeViewer, refreshViewer, viewArticle, viewerOpen, viewImages, viewPost } from './lib/viewerStore';
export { articleImageEntries, imageEntries, imageFileRows, postImageEntries } from './lib/viewerMenu';
