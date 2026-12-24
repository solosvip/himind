// 图片墙上写的名字：去掉后缀；电脑自动起的截屏名字只是一串日期时间（日期旁边已经写了），就写「截屏」
const SHOT = /^(截屏|截图|屏幕截图|屏幕快照|screenshot|screen shot|cleanshot)[\s_-]*\d(\d|[\s._:@x-]|上午|下午|at|am|pm)*$/i;

export function photoName(file: string): string {
  const name = file.replace(/\.[a-z0-9]{2,5}$/i, '').trim() || file;
  return SHOT.test(name) ? '截屏' : name;
}
