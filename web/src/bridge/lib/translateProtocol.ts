// 翻译外文推文（第 1 段第 23 张工单，后台的 TranslateAPI）：点「翻译」时发，回重算好的详情（detailProtocol.ts），网页照它换上中文。
// part 是 main（第一条、推文串、它们引用的、作者补充一次翻完）或一条评论的推文编号（别人的评论各自点），
// 或者 comments: 后面接几条评论的编号、逗号隔开（评论区的「全部翻译」几条一组要，Reddit这条线第 09 张）。
// 还没给「外文翻译」选模型时后台回 428，这边读成 reason 'unset'，提示条带「去设置」。
export const TRANSLATE_PATH = '/v1/items/translate';
/** 翻译视频的文字稿（待定第 29 张，文字稿卡片右上角的「翻译」）：正文和转文字一样（哪条收藏的哪个视频），回这个视频的文字稿；没选模型一样回 428 */
export const TRANSCRIPT_TRANSLATE_PATH = '/v1/items/transcribe/translate';
export const NO_MODEL_STATUS = 428;
export const TRANSLATE_MAIN = 'main';
const COMMENTS = 'comments:';

/** 几条评论一回翻的 part */
export const translateComments = (ids: readonly string[]) => COMMENTS + ids.join(',');
/** part 是几条评论一回翻的：那几条的编号；不是 null */
export const commentIdsOf = (part: string): string[] | null => (part.startsWith(COMMENTS) ? part.slice(COMMENTS.length).split(',').filter(Boolean) : null);

export const translateBody = (id: number, part: string) => ({ id, part });
