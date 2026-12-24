/**
 * 把左栏里的一行滚到看得见，上下各多留一行；整组收着的不动。不用 scrollIntoView：Chrome 会顺手把「下一个 Tab 从哪起」挪到这一行，
 * 键盘刚在右边走进一页，再按 Tab 就掉回左栏来了
 */
export function reveal(row: HTMLElement) {
  if (row.closest('[inert]')) return;
  const box = row.closest('.sb-scope')!;
  const [at, seen, room] = [row.getBoundingClientRect(), box.getBoundingClientRect(), row.offsetHeight];
  const [over, under] = [seen.top - (at.top - room), at.bottom + room - seen.bottom];
  if (over > 0) box.scrollTop -= over;
  else if (under > 0) box.scrollTop += under;
}
