/** 自动做的一样花的是谁的钱：选的是本机 AI 工具、ChatGPT 时用订阅里的额度，别的走接口、按用量收 */
export const paidBy = (subscribed: boolean): string => (subscribed ? '使用订阅中的额度' : '会产生接口费用');
