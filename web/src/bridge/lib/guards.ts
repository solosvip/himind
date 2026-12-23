// 读后台、外框发来的数据时用的几样小判断：是不是一组字段、整数、不小于 0 的数。各个协议文件都用，经 protocol.ts 转出去；
// 单放一处，卡片数据（cardFacts.ts）用它们时不用反过来引 protocol.ts。
export type Fields = Record<string, unknown>;
export const isFields = (value: unknown): value is Fields => typeof value === 'object' && value !== null && !Array.isArray(value);
export const isInteger = (value: unknown): value is number => Number.isInteger(value);
export const isCount = (value: unknown): value is number => isInteger(value) && value >= 0;
