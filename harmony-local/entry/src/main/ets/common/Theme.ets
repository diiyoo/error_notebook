/** 全局配色与几个小工具，避免每个页面各写一套。 */
export class Palette {
  static readonly bg: string = '#FAF9F6';
  static readonly card: string = '#FFFFFF';
  static readonly text: string = '#1F2328';
  static readonly sub: string = '#6B7280';
  static readonly primary: string = '#0F766E';
  static readonly border: string = '#E7E5E4';
  static readonly danger: string = '#B91C1C';
}

/** 科目配色：同一个科目在任何页面都是同一个颜色。 */
export function subjectColor(subject: string): string {
  const table: string[] = ['#0F766E', '#B45309', '#1D4ED8', '#7C3AED', '#BE123C',
    '#15803D', '#0E7490', '#A16207', '#4338CA', '#4B5563'];
  let sum = 0;
  for (let i = 0; i < subject.length; i++) {
    sum += subject.charCodeAt(i);
  }
  return table[sum % table.length];
}

/** 时间戳 → "3 分钟前" 这种。 */
export function fromNow(ts: number): string {
  const diff = Date.now() - ts;
  if (diff < 60000) {
    return '刚刚';
  }
  if (diff < 3600000) {
    return Math.floor(diff / 60000).toString() + ' 分钟前';
  }
  if (diff < 86400000) {
    return Math.floor(diff / 3600000).toString() + ' 小时前';
  }
  const d = new Date(ts);
  return (d.getMonth() + 1).toString() + '月' + d.getDate().toString() + '日';
}
