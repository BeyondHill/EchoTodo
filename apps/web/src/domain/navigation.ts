import { localDate } from './views.ts';

export function monthGrid(selected:string) {
  const base=new Date(selected+'T12:00:00');
  base.setDate(1);
  const start=(base.getDay()+6)%7;
  const last=new Date(base);
  last.setMonth(last.getMonth()+1,0);
  const length=Math.ceil((start+last.getDate())/7)*7;
  return Array.from({length},(_,index)=>{
    const date=new Date(base);
    date.setDate(1-start+index);
    return localDate(date);
  });
}

export function swipeDirection(dx:number,dy:number) {
  if(Math.abs(dx)<68 || Math.abs(dx)<Math.abs(dy)*1.7) return null;
  return dx>0?'right':'left';
}

export type ThemeMode='system'|'light'|'dark';
export function themeFor(mode:string,dark:boolean) {
  return mode==='light'||mode==='dark'?mode:dark?'dark':'light';
}
