// 原网站拿不到时替换图上写的字（媒体下载第 01 张）：所有来源一样，视频写「原视频」，图片和动图写「原图」。
// 列表、详情、看大图都用这一处（Picture 的 lostLabel）
export const unavailableLabel = (kind: 'image' | 'clip' | 'video') => (kind === 'video' ? '原视频已不可访问' : '原图已不可访问');

/** 原地址几天就失效的来源（Instagram这条线第 04 张）：没下载到本机、地址过了期。不写成「已不可访问」，看不出是没下载 */
export const EXPIRED_LABEL = '未下载，原地址已失效';

/** 存好了、本机的文件却打不开（丢了、坏了），备份里还有（备份整理第 10 张） */
export const LOCAL_LOST_LABEL = '本机文件已丢失';

/** 电脑上拖进来的原件另分得出「还在、但坏了」（后台详情里带着） */
export const localLostLabel = (damaged: boolean | undefined) => (damaged ? '本机文件已损坏' : LOCAL_LOST_LABEL);
