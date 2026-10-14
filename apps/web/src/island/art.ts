import { isoPoint, ISLAND_ZOOM, SCENE_HEIGHT, SCENE_WIDTH } from './scene.ts';
import type { IslandBuilding, IslandScene } from './scene.ts';

type Ctx=CanvasRenderingContext2D;
type Point={x:number;y:number};
const pencil='#626457';
function polygon(ctx:Ctx,points:Point[],fill:string,stroke?:string) {
  ctx.beginPath(); points.forEach((p,k)=>k?ctx.lineTo(p.x,p.y):ctx.moveTo(p.x,p.y)); ctx.closePath();
  ctx.fillStyle=fill; ctx.fill(); if(stroke){ctx.strokeStyle=stroke;ctx.lineWidth=1.2;ctx.lineJoin='round';ctx.stroke();}
}
function ellipse(ctx:Ctx,x:number,y:number,rx:number,ry:number,color:string,stroke?:string) {
  ctx.beginPath();ctx.ellipse(x,y,rx,ry,0,0,Math.PI*2);ctx.fillStyle=color;ctx.fill();
  if(stroke){ctx.strokeStyle=stroke;ctx.lineWidth=1.2;ctx.stroke();}
}
function line(ctx:Ctx,points:Point[],color:string,width=2) {
  ctx.beginPath();points.forEach((p,k)=>k?ctx.lineTo(p.x,p.y):ctx.moveTo(p.x,p.y));
  ctx.strokeStyle=color;ctx.lineWidth=width;ctx.lineCap='round';ctx.lineJoin='round';ctx.stroke();
}
function box(ctx:Ctx,i:number,j:number,w:number,d:number,h:number,top:string,left:string,right:string) {
  const a=isoPoint(i,j),b=isoPoint(i+w,j),c=isoPoint(i+w,j+d),e=isoPoint(i,j+d);
  const raised=(p:Point)=>({x:p.x,y:p.y-h});
  const stroke=h>0?pencil:undefined;
  polygon(ctx,[e,c,raised(c),raised(e)],left,stroke);
  polygon(ctx,[b,c,raised(c),raised(b)],right,stroke);
  polygon(ctx,[raised(a),raised(b),raised(c),raised(e)],top,stroke);
}
function noise(i:number,j:number,seed=0) { const n=Math.sin(i*127.1+j*311.7+seed*43.3)*43758.5453;return n-Math.floor(n); }
function land(i:number,j:number) {
  const angle=Math.atan2(j-8,i-8);
  return Math.hypot(i-8,j-8)<7.55+.5*Math.sin(angle*3)+.35*Math.cos(angle*5);
}
function tree(ctx:Ctx,i:number,j:number,pine=false,scale=1) {
  const {x,y}=isoPoint(i,j);ellipse(ctx,x+4,y+3,16*scale,7*scale,'#6b70541a');
  line(ctx,[{x,y},{x:x+1,y:y-34*scale}],pencil,5*scale);
  if(pine) {
    for(let k=0;k<3;k++) polygon(ctx,[{x:x-21*scale+k*4*scale,y:y-15*scale-k*12*scale},{x,y:y-54*scale-k*7*scale},{x:x+21*scale-k*4*scale,y:y-15*scale-k*12*scale}],['#a6b77e','#bfce95','#d6e2af'][k]!,pencil);
  } else {
    ellipse(ctx,x-9*scale,y-34*scale,18*scale,23*scale,'#b8c994',pencil);
    ellipse(ctx,x+9*scale,y-42*scale,21*scale,25*scale,'#d6e2af',pencil);
    ellipse(ctx,x,y-52*scale,17*scale,21*scale,'#e4ebc9',pencil);
  }
}
function flower(ctx:Ctx,i:number,j:number,color='#efcf98') {
  const {x,y}=isoPoint(i,j);line(ctx,[{x,y},{x:x+1,y:y-7}],'#648468',1.5);
  ellipse(ctx,x-2,y-7,3,2,color);ellipse(ctx,x+3,y-7,3,2,color);ellipse(ctx,x,y-10,2,3,color);ellipse(ctx,x,y-7,1.5,1.5,'#bf925c');
}
function rock(ctx:Ctx,i:number,j:number,s=1) {
  const {x,y}=isoPoint(i,j);polygon(ctx,[{x:x-15*s,y},{x:x-10*s,y:y-15*s},{x:x+3*s,y:y-22*s},{x:x+17*s,y:y-5*s},{x:x+9*s,y:y+4*s}],'#bdc1ad',pencil);
  polygon(ctx,[{x:x-10*s,y:y-15*s},{x:x+3*s,y:y-22*s},{x:x+17*s,y:y-5*s},{x:x+3*s,y:y-10*s}],'#c4c9b5');
}
function fence(ctx:Ctx,i:number,j:number,length:number) {
  for(let k=0;k<=length;k++){const p=isoPoint(i+k,j);line(ctx,[p,{x:p.x,y:p.y-16}],'#ae9165',3);}
  for(const h of [6,13]) line(ctx,[isoPoint(i,j,h),isoPoint(i+length,j,h)],'#c3a77a',2.5);
}
function lamp(ctx:Ctx,i:number,j:number) {
  const {x,y}=isoPoint(i,j);ellipse(ctx,x,y+1,5,2,'#65816840');line(ctx,[{x,y},{x,y:y-30}],'#6c7c6d',2);
  ctx.fillStyle='#faf0b9';ctx.fillRect(x-4,y-37,8,8);polygon(ctx,[{x:x-6,y:y-37},{x,y:y-41},{x:x+6,y:y-37}],'#738477');
}
function foundation(ctx:Ctx,i:number,j:number) {
  box(ctx,i-1.4,j-1.2,2.8,2.4,5,'#e1d4b7','#b6a789','#cbbca0');
  box(ctx,i+.9,j+1.6,.35,1.4,5,'#c4a77b','#947556','#b39168');
  box(ctx,i+.4,j+1.6,.35,1.4,8,'#d4b684','#947556','#b39168');
  const p=isoPoint(i-1.1,j+1.7);line(ctx,[p,{x:p.x,y:p.y-18}],'#9d7b52',2);
  polygon(ctx,[{x:p.x,y:p.y-19},{x:p.x+12,y:p.y-16},{x:p.x,y:p.y-12}],'#d28b66');
}
function scaffolding(ctx:Ctx,i:number,j:number,height:number) {
  const a=isoPoint(i-1.6,j+1.5),b=isoPoint(i+1.6,j+1.5);
  for(const p of [a,b])line(ctx,[p,{x:p.x,y:p.y-height}],'#ad8b60',3);
  for(const h of [12,height-5]) line(ctx,[{x:a.x,y:a.y-h},{x:b.x,y:b.y-h}],'#bf9e6e',2);
  line(ctx,[{x:a.x,y:a.y-4},{x:b.x,y:b.y-height+3}],'#c9ac7b',1.5);
}
function house(ctx:Ctx,b:IslandBuilding) {
  const {i,j,construction:c}=b;foundation(ctx,i,j);if(!c)return;
  if(c===1) {
    for(const [di,dj] of [[-1,-1],[1,-1],[-1,1],[1,1]]){const p=isoPoint(i+di!,j+dj!);line(ctx,[p,{x:p.x,y:p.y-44}],'#ba9867',4);}
    scaffolding(ctx,i,j,48);return;
  }
  box(ctx,i-1.2,j-1,2.4,2,41,'#ebdfbc','#cbbc96','#f1e7cb');
  const p=isoPoint(i,j+1);polygon(ctx,[{x:p.x-10,y:p.y-3},{x:p.x+3,y:p.y+3},{x:p.x+3,y:p.y-22},{x:p.x-10,y:p.y-28}],'#897259');
  const w=isoPoint(i+1.2,j-.2);polygon(ctx,[{x:w.x-2,y:w.y-16},{x:w.x-2,y:w.y-30},{x:w.x-16,y:w.y-23},{x:w.x-16,y:w.y-9}],'#88a7a1','#faf4d8');
  const a=isoPoint(i-1.5,j-1.25,43),d=isoPoint(i-1.5,j+1.25,43),e=isoPoint(i+1.5,j+1.25,43),z=isoPoint(i+1.5,j-1.25,43);
  const r1=isoPoint(i-1.5,j,64),r2=isoPoint(i+1.5,j,64);
  polygon(ctx,[a,z,r2,r1],c===3?'#edc88c':'#d8c8a0',pencil);polygon(ctx,[d,e,r2,r1],c===3?'#dcb276':'#c2b58f',pencil);
  polygon(ctx,[z,e,r2],'#f5e9bf',pencil);
  if(c===2){scaffolding(ctx,i,j,54);return;}
  for(let k=1;k<5;k++)line(ctx,[{x:d.x+(r1.x-d.x)*k/5,y:d.y+(r1.y-d.y)*k/5},{x:e.x+(r2.x-e.x)*k/5,y:e.y+(r2.y-e.y)*k/5}],'#997e54',1);
  box(ctx,i-.8,j-.45,.4,.4,76,'#b09b87','#8f7a67','#b7a18a');
  for(let k=0;k<4;k++)flower(ctx,i-.8+k*.4,j+1.35,k%2?'#f0d493':'#df9a86');
}
function lighthouse(ctx:Ctx,b:IslandBuilding) {
  const {i,j,construction:c}=b;foundation(ctx,i,j);if(!c)return;
  const {x,y}=isoPoint(i,j);const h=c===1?28:76;
  polygon(ctx,[{x:x-17,y:y-4},{x:x+17,y:y-4},{x:x+11,y:y-h},{x:x-11,y:y-h}],'#fff4ce',pencil);
  polygon(ctx,[{x,y:y-4},{x:x+17,y:y-4},{x:x+11,y:y-h},{x,y:y-h}],'#c9cfb8');
  ellipse(ctx,x,y-4,17,6,'#e7ddc1');
  if(c>1){ctx.fillStyle='#89aaa1';ctx.fillRect(x-12,y-49,24,11);ctx.fillStyle='#7a8d82';ctx.fillRect(x-3,y-69,6,9);}
  if(c<3){scaffolding(ctx,i,j,h);return;}
  box(ctx,i-.6,j-.6,1.2,1.2,83,'#eee7cd','#cfcbb3','#f6efcf');
  polygon(ctx,[{x:x-13,y:y-85},{x:x+13,y:y-85},{x:x+13,y:y-101},{x:x-13,y:y-101}],'#b6d4c8','#728f86');
  line(ctx,[{x,y:y-85},{x,y:y-102}],'#718f84',2);
  polygon(ctx,[{x:x-18,y:y-103},{x,y:y-117},{x:x+18,y:y-103}],'#edc88c',pencil);
  ellipse(ctx,x,y-92,4,5,'#fff0b2');
}
function garden(ctx:Ctx,b:IslandBuilding) {
  const {i,j,construction:c}=b;
  for(let row=0;row<3;row++) {
    box(ctx,i-1.5,j-1.3+row*.9,3,.6,4,'#a48964','#8b7252','#b89b70');
    if(c)for(let k=0;k<5;k++){const di=i-1.1+k*.5,dj=j-1.1+row*.9;if(c===1){const p=isoPoint(di,dj);line(ctx,[p,{x:p.x,y:p.y-7}],'#638669',2);ellipse(ctx,p.x+3,p.y-6,4,2,'#a0b67b');}else flower(ctx,di,dj,['#e9b59a','#edd49a','#b6c5a1'][row]!);}
  }
  const p=isoPoint(i+1.9,j+.4);line(ctx,[p,{x:p.x-3,y:p.y-19}],'#a28159',2);ellipse(ctx,p.x,p.y,5,3,'#8b9a93');
  if(c<3)return;
  fence(ctx,i-1.7,j+1.7,3);lamp(ctx,i+2,j-1.3);
  const a=isoPoint(i-1.5,j-1.6),z=isoPoint(i+1.5,j-1.6);
  line(ctx,[a,{x:a.x,y:a.y-35},{x:z.x,y:z.y-35},z],'#a5b77e',4);
  for(let k=0;k<7;k++)ellipse(ctx,a.x+(z.x-a.x)*k/6,a.y+(z.y-a.y)*k/6-35,4,5,k%2?'#e0a08c':'#a9be84');
}
export function paintIsland(ctx:Ctx,scene:IslandScene) {
  ctx.clearRect(0,0,SCENE_WIDTH,SCENE_HEIGHT);
  ctx.save();ctx.translate(380,310);ctx.scale(ISLAND_ZOOM,ISLAND_ZOOM);ctx.translate(-380,-310);
  ellipse(ctx,380,375,276,99,'#d4e2db38');ellipse(ctx,380,357,268,96,'#ffffff80');
  const cells: {i:number;j:number}[]=[];
  for(let i=0;i<17;i++)for(let j=0;j<17;j++)if(land(i,j))cells.push({i,j});
  cells.sort((a,b)=>a.i+a.j-b.i-b.j);
  for(const {i,j} of cells) {
    const edge=!land(i+1,j)||!land(i,j+1)||!land(i-1,j)||!land(i,j-1);
    box(ctx,i-.5,j-.5,1,1,0,edge?'#f5e8bb':['#d6e2af','#d9e4b8','#d3dfac','#dce7bc'][Math.floor(noise(i,j)*4)]!,'#b6a079','#c6b18a');
    for(const [di,dj] of [[1,0],[0,1]])if(!land(i+di!,j+dj!)){
      const a=di?isoPoint(i+.5,j-.5):isoPoint(i-.5,j+.5),b=isoPoint(i+.5,j+.5);
      polygon(ctx,[a,b,{x:b.x,y:b.y+24},{x:a.x,y:a.y+24}],di?'#e3d0a2':'#ccb98d','#999779');
      line(ctx,[{x:a.x,y:a.y+8},{x:b.x,y:b.y+8}],'#c2b187',1);
    }
    if(!edge&&noise(i,j,3)>.75){const p=isoPoint(i,j);line(ctx,[{x:p.x-2,y:p.y},{x:p.x,y:p.y-3},{x:p.x+2,y:p.y}],'#92aa74',1);}
  }
  // Keep the starting island sparse. Only real projects create buildings.
  const queue:{depth:number;draw:()=>void}[]=[];
  const add=(i:number,j:number,draw:()=>void)=>queue.push({depth:i+j,draw});
  for(const [i,j,pine,s] of [[4,3,0,.85],[8,2,1,.8],[14,8,0,.75]])add(i!,j!,()=>tree(ctx,i!,j!,!!pine,s!));
  for(const [i,j,s] of [[6,2,.7],[3,9,.45]])add(i!,j!,()=>rock(ctx,i!,j!,s!));
  for(const b of scene.buildings)add(b.i,b.j,()=>({house,lighthouse,garden}[b.type](ctx,b)));
  queue.sort((a,b)=>a.depth-b.depth).forEach(item=>item.draw());
  ctx.restore();
}
export function paintAtmosphere(ctx:Ctx,time:number) {
  // The surrounding world owns the sky/sea backdrop; keep canvas edges seamless.
  ctx.clearRect(0,0,SCENE_WIDTH,SCENE_HEIGHT);
  ellipse(ctx,621,82,20,20,'#f9e5a0','#929077');
  for(let k=0;k<20;k++){const x=35+noise(k,1)*690,y=165+noise(k,3)*340;line(ctx,[{x,y:y+Math.sin(time*.7+k)*2},{x:x+14+noise(k,4)*17,y:y+Math.sin(time*.7+k)*2-1}],'#b9c9c16b',1.2);}
}
export function paintLife(ctx:Ctx,scene:IslandScene,time:number) {
  for(let k=0;k<3;k++){const x=140+k*30+Math.sin(time*.08)*75,y=87+k*13+Math.sin(time*.5+k)*3;line(ctx,[{x:x-5,y:y+2},{x,y},{x:x+5,y:y+2}],pencil,1.3);}
  ctx.save();ctx.translate(380,310);ctx.scale(ISLAND_ZOOM,ISLAND_ZOOM);ctx.translate(-380,-310);
  for(const b of scene.buildings)if(b.type==='house'&&b.construction===3){const p=isoPoint(b.i-.6,b.j-.25,80);for(let k=0;k<3;k++){const f=(time*.23+k/3)%1;ellipse(ctx,p.x+Math.sin(f*5)*5,p.y-f*27,3+f*6,3+f*3,`rgba(250,247,224,${(1-f)*.5})`);}}
  ctx.restore();
}
