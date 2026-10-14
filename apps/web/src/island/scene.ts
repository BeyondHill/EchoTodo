import type { Project, Workspace } from '../domain/model.ts';
import { stageProgress } from '../domain/tasks.ts';

export const SCENE_WIDTH = 760;
export const SCENE_HEIGHT = 570;
export const ISLAND_ZOOM = 1.25;
export function isoPoint(i:number,j:number,height=0) {
  return {x:380+(i-j)*18,y:160+(i+j)*9-height};
}
export interface IslandBuilding {
  projectId:string; name:string; type:Project['building']; status:Project['status'];
  progress:number; construction:0|1|2|3; hasStages:boolean;
  completedStages:number; totalStages:number; nextStep:string; i:number; j:number;
}
export interface IslandScene {
  buildings:IslandBuilding[]; page:number; pageCount:number; totalProjects:number;
}
export function buildIslandScene(state:Workspace,page=0):IslandScene {
  const projects=state.projects.filter(p=>p.status!=='archived');
  const pageCount=Math.max(1,Math.ceil(projects.length/3));
  const current=Math.min(pageCount-1,Math.max(0,Number.isFinite(page)?Math.floor(page):0));
  const slots=[[5,8],[9,5],[11,10]];
  return {page:current,pageCount,totalProjects:projects.length,buildings:projects.slice(current*3,current*3+3).map((project,index)=>{
    const tasks=state.tasks.filter(t=>t.projectId===project.id);
    const stages=tasks.filter(t=>t.kind==='stage');
    const ratios=stages.map(t=>stageProgress(tasks,t.id).ratio);
    const progress=ratios.length?ratios.reduce((a,b)=>a+b,0)/ratios.length:0;
    const construction=progress===0?0:progress<.5?1:progress<1?2:3;
    return {projectId:project.id,name:project.title,type:project.building,status:project.status,
      progress,construction,hasStages:stages.length>0,completedStages:ratios.filter(r=>r===1).length,
      totalStages:stages.length,nextStep:tasks.find(t=>t.status!=='done'&&t.nextStep)?.nextStep ?? tasks.find(t=>t.status!=='done'&&t.kind==='task')?.title ?? '',i:slots[index]![0]!,j:slots[index]![1]!};
  })};
}
export function constructionLabel(building:IslandBuilding) {
  return building.hasStages?['地基待建','搭起框架','屋顶与收尾','阶段全部完成'][building.construction]:'待建设 · 尚无阶段目标';
}
export function islandSummary(state:Workspace) {
  const projects=state.projects.filter(p=>p.status!=='archived');
  const ids=new Set(projects.map(p=>p.id));
  const stages=state.tasks.filter(t=>t.kind==='stage'&&t.projectId&&ids.has(t.projectId));
  return {projects:projects.length,completedStages:stages.filter(t=>stageProgress(state.tasks,t.id).ratio===1).length,totalStages:stages.length};
}
