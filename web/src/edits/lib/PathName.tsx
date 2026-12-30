// 一类的名字；在别的分类下面的，前面淡淡写着是哪一个。
export function PathName({ name, up }: { name: string; up: string | null }) {
  return <>{up && <i className="ed-up">{up} / </i>}{name}</>;
}
