import type { Task } from './model.ts';

export function mergeTaskEdits(original:Task,current:Task|undefined,draft:Task):Task {
  return mergeEdits({...original,urgent:original.urgent ?? false},current?{...current,urgent:current.urgent ?? false}:undefined,{...draft,urgent:draft.urgent ?? false});
}

export function mergeEdits<T extends {id:string}>(original:T, current:T|undefined, draft:T):T {
  if (!current) throw new Error('原记录已不存在，草稿未保存，请先核对当前数据');
  const merged={...current};
  for (const key of Object.keys(draft) as (keyof T)[]) {
    if (draft[key] === original[key]) continue;
    if (current[key] !== original[key] && current[key] !== draft[key]) throw new Error('另一页面已修改同一内容，草稿尚未保存；请保留输入并重新打开记录核对');
    merged[key]=draft[key];
  }
  return merged;
}
