// 视频转文字（视频转文字第 01 张，规格 .scratch/视频转文字/spec.md；待定第 29 张改成一行胶囊加一张卡片）：推文详情属性表里「视频文字」那一行——
// 一个视频一颗胶囊（转文字、排着、在转几成、在整理、没转成和重试、转好了），点转好的展开卡片：整理稿、时间线（时间点了从那一秒放）。
// 只管画，转不转、去不去设置、点了还没回话（busy）由用它的地方交进来（useTranscribeActions 给；推文详情、公众号连这些一起用 useVideoTexts）。
export { VideoTexts } from './lib/VideoTexts';
export type { VideoText, VideoTextsProps } from './lib/VideoTexts';
// 从搜索结果点开时，文字稿里有搜到的词的那个视频（卡片自己展开，待定第 44 张）
export { transcriptHas } from './lib/searchHit';
// 视频详情里当正文的「文字稿」（抖音这条线第 07 张）：转好了是整份，没转好是一颗胶囊
export { TranscriptSection } from './lib/TranscriptSection';
export type { TranscriptSectionProps } from './lib/TranscriptSection';
// 转不转、整理、翻译和它们的状态（推文详情、视频详情共用）：问服务设好没有、点了叫后台、没开始的提示条
export { useTranscribeActions } from './lib/useTranscribeActions';
export type { TranscribeActions } from './lib/useTranscribeActions';
// 「视频文字」那一行连转不转一起（推文详情、公众号原版下面的信息表共用，公众号这条线第 25 张）
export { useVideoTexts } from './lib/useVideoTexts';
export type { VideoTextsUse } from './lib/useVideoTexts';
// 跟着放到哪亮（2026-12-17 用户在问答台定）：文字稿要知道视频放到第几秒——本机的 <video> 用 videoClock，嵌着的 YouTube 由用它的地方 set（manualClock）
export { manualClock, videoClock } from './lib/playClock';
export type { ManualClock, PlayClock } from './lib/playClock';
// 声音要临时下、下载工具还没下过时先问的那一句（详情和列表多选两处共用）
export { askSpeechTools } from './lib/askSpeechTools';
// 没开始转时的提示条（详情和列表多选两处共用）
export { showTranscribeRefused, showTranslateRefused } from './lib/refused';
