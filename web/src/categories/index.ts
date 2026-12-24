// 分类（第 1 段第 13 张工单，CONTEXT.md「分类」）：图片、GitHub 各有自己的一套，别的来源共用一套；一条可以在几个分类里。对外只有这一个入口。
// 这一份分类和侧栏正在改哪个名字（useCategories）、放进分类的小面板（openCategoryPicker）、换图标的小面板（openIconPicker）、看和改分类说明的小面板（openNotePanel）和一个分类画哪个图标（categoryIcon）、名字的规矩（names）。
// 哪条在哪些分类里跟着列表那一条走（Item.categories）；放进、移出由用的地方经 shell.categories.file 去做。
export { useCategories } from './lib/useCategories';
export type { Categories, Editing } from './lib/useCategories';
export { openCategoryPicker } from './lib/openPicker';
export type { PickerProps } from './lib/CategoryPicker';
export { openIconPicker } from './lib/openIconPicker';
export { openNotePanel } from './lib/openNotePanel';
export { categoryIcon } from './lib/categoryIcons';
export { cleanName, freshName } from './lib/names';
export { branches, categoriesFor, categoryPath, childIds, homesFor, shownCategories, withChildren, type ShownCategory } from './lib/tree';
