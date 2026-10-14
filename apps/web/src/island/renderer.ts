import { paintAtmosphere, paintIsland, paintLife } from './art.ts';
import { SCENE_HEIGHT, SCENE_WIDTH } from './scene.ts';
import type { IslandScene } from './scene.ts';

/** Drawing is independent from the workspace store and persistence. */
export class IslandRenderer {
  private ctx:CanvasRenderingContext2D;
  private cache=document.createElement('canvas');
  private resize:ResizeObserver;
  private intersection:IntersectionObserver;
  private media=window.matchMedia('(prefers-reduced-motion: reduce)');
  private frame=0;
  private last=0;
  private time=0;
  private visible=true;
  private disposed=false;
  private width=0;
  private height=0;
  constructor(private canvas:HTMLCanvasElement,private scene:IslandScene,private reduced=false) {
    const ctx=canvas.getContext('2d');if(!ctx)throw new Error('浏览器暂不支持小岛画布，仍可使用下方项目入口。');
    this.ctx=ctx;this.cache.width=SCENE_WIDTH*2;this.cache.height=SCENE_HEIGHT*2;
    this.rebuild();
    this.resize=new ResizeObserver(()=>this.measure());this.resize.observe(canvas);
    this.intersection=new IntersectionObserver(entries=>{this.visible=entries[0]?.isIntersecting??false;this.restart();});this.intersection.observe(canvas);
    document.addEventListener('visibilitychange',this.restart);
    this.media.addEventListener('change',this.restart);this.measure();
  }
  update(scene:IslandScene,reduced:boolean) {this.scene=scene;this.reduced=reduced;this.rebuild();this.restart();}
  private rebuild() {
    const ctx=this.cache.getContext('2d');if(!ctx)throw new Error('无法绘制小岛场景。');
    ctx.setTransform(2,0,0,2,0,0);paintIsland(ctx,this.scene);
  }
  private measure() {
    const rect=this.canvas.getBoundingClientRect();const dpr=Math.min(2,window.devicePixelRatio||1);
    this.width=Math.max(1,Math.round(rect.width*dpr));this.height=Math.max(1,Math.round(rect.height*dpr));
    this.canvas.width=this.width;this.canvas.height=this.height;this.restart();
  }
  private restart=()=>{
    cancelAnimationFrame(this.frame);this.last=0;
    if(this.disposed)return;
    this.draw();if(!document.hidden&&this.visible&&!this.reduced&&!this.media.matches)this.frame=requestAnimationFrame(this.tick);
  };
  private tick=(timestamp:number)=>{
    if(this.disposed)return;
    if(!this.last||timestamp-this.last>=1000/30){this.time+=this.last?Math.min(.1,(timestamp-this.last)/1000):0;this.last=timestamp;this.draw();}
    this.frame=requestAnimationFrame(this.tick);
  };
  private draw() {
    if(!this.width)return;
    this.ctx.setTransform(this.width/SCENE_WIDTH,0,0,this.height/SCENE_HEIGHT,0,0);
    paintAtmosphere(this.ctx,this.time);this.ctx.drawImage(this.cache,0,0,SCENE_WIDTH,SCENE_HEIGHT);paintLife(this.ctx,this.scene,this.time);
  }
  dispose() {
    this.disposed=true;cancelAnimationFrame(this.frame);this.resize.disconnect();this.intersection.disconnect();
    document.removeEventListener('visibilitychange',this.restart);this.media.removeEventListener('change',this.restart);
  }
}
