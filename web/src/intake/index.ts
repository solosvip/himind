// 进知识库模块（第 1 段第 34 张工单，照新原型 入库.js）：startIntake 开始进几条（拖到了知识库的某个分类上时带着它），
// IntakeSheet 是窗口里唯一的那个进知识库的弹出窗口（App 摆在根上）。跟着知识库藏着（Shell.later），第 4 段接上真的编译。对外只有这一个入口。
export { closeIntake, startIntake, useIntakeRun } from './lib/intakeStore';
export { IntakeSheet } from './lib/IntakeSheet';
export type { IntakeSheetProps } from './lib/IntakeSheet';
