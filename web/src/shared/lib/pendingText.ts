// 只存了链接、内容待补全的一条（第 24 张）：列表那一行和详情里写同一句说明
export const PENDING_NOTE = '待补全：仅收到链接。打开原帖并用插件保存一次即可补全。';

/** 待补全的那一条名字那一行写什么：认得账号写 @账号，不认得写「X 推文」 */
export function pendingTitle(authorHandle: string): string {
  return authorHandle ? `@${authorHandle}` : 'X 推文';
}
