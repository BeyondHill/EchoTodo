import { localDate } from './views.ts';
export function calendarFestival(date:string):string|null {
  if(!date || resolveSelectedDay(date,'')!==date)return null;
  const solar:Record<string,string>={'01-01':'元旦','05-01':'劳动节','10-01':'国庆'};
  const lunar:Record<string,string>={'正月初一':'春节','正月十五':'元宵','五月初五':'端午','八月十五':'中秋'};
  const lunarDate=lunarDateLabel(date);
  const names=[solar[date.slice(5)],lunarDate?lunar[lunarDate.full]:undefined].filter(Boolean);
  return names.length?names.join('·'):null;
}
let lunarFormatter:Intl.DateTimeFormat|null|undefined;
const lunarDays=['初一','初二','初三','初四','初五','初六','初七','初八','初九','初十','十一','十二','十三','十四','十五','十六','十七','十八','十九','二十','廿一','廿二','廿三','廿四','廿五','廿六','廿七','廿八','廿九','三十'];
export function lunarDateLabel(date:string):{label:string;full:string}|null {
  if(resolveSelectedDay(date,'')!==date || !date)return null;
  try {
    if(lunarFormatter===undefined) {
      const formatter=new Intl.DateTimeFormat('zh-CN-u-ca-chinese',{month:'long',day:'numeric',timeZone:'Asia/Shanghai'});
      lunarFormatter=formatter.resolvedOptions().calendar==='chinese'?formatter:null;
    }
    if(!lunarFormatter)return null;
    const parts=lunarFormatter.formatToParts(new Date(`${date}T12:00:00Z`));
    const month=parts.find(part=>part.type==='month')?.value;
    const day=Number(parts.find(part=>part.type==='day')?.value);
    const dayLabel=lunarDays[day-1];
    if(!month || !dayLabel)return null;
    return {label:day===1?month:dayLabel,full:`${month}${dayLabel}`};
  } catch {return null;} // Unsupported calendars must not prevent task rendering.
}
export function shiftCalendarMonth(date:string,offset:number):string {
  const selected=new Date(`${date}T12:00:00`);
  const day=selected.getDate();
  selected.setDate(1);
  selected.setMonth(selected.getMonth()+offset);
  const end=new Date(selected);
  end.setMonth(end.getMonth()+1,0);
  selected.setDate(Math.min(day,end.getDate()));
  return localDate(selected);
}

export function calendarWeek(now=new Date()) {
  const monday=new Date(now.getFullYear(),now.getMonth(),now.getDate());
  monday.setDate(monday.getDate()-(monday.getDay()+6)%7);
  return Array.from({length:7},(_,index)=>{
    const date=new Date(monday);
    date.setDate(monday.getDate()+index);
    return {date:localDate(date),day:date.getDate(),label:['一','二','三','四','五','六','日'][index]!};
  });
}

export function resolveSelectedDay(value:unknown,today:string):string {
  if(typeof value!=='string' || !/^\d{4}-\d{2}-\d{2}$/.test(value))return today;
  const date=new Date(`${value}T12:00:00`);
  return Number.isFinite(date.getTime()) && localDate(date)===value ? value : today;
}

export function dateOutsideRange(date:Date,min='',max=''):boolean {
  const day=localDate(date);
  return !!((min&&day<min)||(max&&day>max));
}
export function quickDate(offset:number,min='',max='',now=new Date()):string|null {
  const date=new Date(now.getFullYear(),now.getMonth(),now.getDate()+offset);
  return dateOutsideRange(date,min,max)?null:localDate(date);
}
