// Original TAMU V11 integer-cell source; V12/V14 weighted joint subdivisions.
// No external model, texture, mocap, or binary mesh dependency.
function buildCharacter() {
 const parts=[
  ["HEAD",[[[-3,25,-3],[4,31,3]],[[-2,24,-2],[3,25,3]],[[-1,23,-1],[2,24,1]]]],
  ["TORSO",[[[-3,12,-2],[4,19,2]],[[-4,19,-2],[5,23,2]]]],
  ["ARM L",[[[-7,12,-2],[-4,23,2]]]],["ARM R",[[[5,12,-2],[8,23,2]]]],
  ["LEG L",[[[-4,0,-2],[0,12,2]],[[-4,0,2],[0,3,3]]]],["LEG R",[[[1,0,-2],[5,12,2]],[[1,0,2],[5,3,3]]]]
 ];
 const slots=[
 [[8,32,24,36],[32,32,33,36],[65,32,24,36],[89,32,33,36],[32,8,33,24],[32,68,33,24]],
 [[138,26,18,30],[156,26,27,30],[183,26,18,30],[201,26,27,30],[156,8,27,18],[156,56,27,18]],
 [[8,131,15,30],[23,131,9,30],[32,131,15,30],[47,131,9,30],[23,116,9,15],[23,161,9,15]],
 [[64,131,15,30],[79,131,9,30],[88,131,15,30],[103,131,9,30],[79,116,9,15],[79,161,9,15]],
 [[120,134,18,33],[138,134,12,33],[150,134,18,33],[168,134,12,33],[138,116,12,18],[138,167,12,18]],
 [[188,134,18,33],[206,134,12,33],[218,134,18,33],[236,134,12,33],[206,116,12,18],[206,167,12,18]]
 ];
 const dirs=[[0,-1],[2,1],[0,1],[2,-1],[1,1],[1,-1]];
 const project=(p,a,s)=>a===2?[s*p[0],-p[1]]:a===0?[-s*p[2],-p[1]]:[p[0],s*p[2]];
 const bounds=pts=>[0,1].map(i=>[Math.min(...pts.map(p=>p[i])),Math.max(...pts.map(p=>p[i]))]);
 const uv=(p,k,a,s,lo,hi)=>{
  let corners=[];for(const x of [lo[0],hi[0]])for(const y of [lo[1],hi[1]])for(const z of [lo[2],hi[2]])corners.push(project([x,y,z],a,s));
  const b=bounds(corners);let t=p.map(v=>project(v,a,s).map((u,i)=>(u-b[i][0])/(b[i][1]-b[i][0])));
  let f=dirs.findIndex(d=>d[0]===a&&d[1]===s);
  if(k===0&&Math.max(...p.map(v=>v[1]))<=24){f=5;let q=p.map(v=>project(v,a,s));const bb=bounds(q);t=q.map(v=>v.map((u,i)=>.30+.40*(u-bb[i][0])/Math.max(bb[i][1]-bb[i][0],1e-9)));}
  else if((k===2||k===3)&&a===1&&[15,16].includes(p[0][1])){f=1;t=p.map(v=>[(v[0]-lo[0])/(hi[0]-lo[0]),((hi[1]-v[1])+.12*(v[2]+2))/(hi[1]-lo[1])]);}
  else if(k>=4&&a===1&&s===1&&p[0][1]===3){f=1;t=p.map(v=>[(v[0]-lo[0])/(hi[0]-lo[0]),.79+.12*(v[2]-2)]);}
  const r=slots[k][f];return t.map(v=>v.map((u,i)=>Math.round((r[i]+Math.max(0,Math.min(1,u))*r[i+2])*1e6)/1e6));
 };
 const all=new Set(),quads=[],counts=[];
 for(let k=0;k<parts.length;k++){
  const boxes=parts[k][1],cells=new Map();
  for(const [lo,hi] of boxes)for(let x=lo[0];x<hi[0];x++)for(let y=lo[1];y<hi[1];y++)for(let z=lo[2];z<hi[2];z++)cells.set([x,y,z].join(","),[x,y,z]);
  const cut=(x,y,z)=>{if(!cells.delete([x,y,z].join(",")))throw Error("missing cut")};
  if(k===0){for(const x of [-3,3])for(const z of [-3,2])cut(x,30,z);for(const x of [-3,3])cut(x,25,2);for(const x of [-2,2])cut(x,24,2);}
  if(k===2||k===3){const x=k===2?-7:7;for(const z of [-2,1])cut(x,22,z);for(let z=-2;z<2;z++)cut(x,15,z);for(const z of [-2,1])cut(x,12,z);}
  for(const key of cells.keys()){if(all.has(key))throw Error("overlap");all.add(key);}
  counts.push(cells.size);
  const lo=k===0?[-3,24,-3]:[0,1,2].map(i=>Math.min(...boxes.map(b=>b[0][i])));
  const hi=k===0?[4,31,3]:[0,1,2].map(i=>Math.max(...boxes.map(b=>b[1][i])));
  const planes=new Map();
  for(const c of cells.values())for(const [a,s] of dirs){const n=c.slice();n[a]+=s;if(cells.has(n.join(",")))continue;const [u,v]=[0,1,2].filter(i=>i!==a);const h=c[a]+(s===1?1:0);const key=[a,s,h].join(",");if(!planes.has(key))planes.set(key,new Map());planes.get(key).set([c[u],c[v]].join(","),[c[u],c[v]]);}
  const before=quads.length;
  const keys=[...planes.keys()].map(s=>s.split(",").map(Number)).sort((a,b)=>a[0]-b[0]||a[1]-b[1]||a[2]-b[2]);
  for(const [a,s,h] of keys){const m=planes.get([a,s,h].join(",")),[u,v]=[0,1,2].filter(i=>i!==a);while(m.size){
   const [x,y]=[...m.values()].sort((a,b)=>a[1]-b[1]||a[0]-b[0])[0];let w=1,hh=1;
   while(m.has([x+w,y].join(",")))w++;
   while(Array.from({length:w},(_,i)=>m.has([x+i,y+hh].join(","))).every(Boolean))hh++;
   for(let i=0;i<w;i++)for(let j=0;j<hh;j++)m.delete([x+i,y+j].join(","));
   let p=[[x,y],[x+w,y],[x+w,y+hh],[x,y+hh]].map(([i,j])=>{const q=[0,0,0];q[a]=h;q[u]=i;q[v]=j;return q;});
   if((a===1?-1:1)*s<0)p=[p[0],p[3],p[2],p[1]];
   const ys=p.map(q=>q[1]),low=Math.min(...ys),high=Math.max(...ys);
   const cuts=k===2||k===3?[15,15.5,16,17.5,18.5,19.5]:k>=4?[3,3.5,4,6,7,8]:[];
   const band=[low,...cuts.filter(v=>low<v&&v<high),high];
   for(let i=0;i<band.length-1;i++){
    const q=p.map(v=>{const t=v.slice();if(high>low)t[1]=v[1]===low?band[i]:band[i+1];return t;});
    const original=uv(p,k,a,s,lo,hi);
    const qUV=q.map((v,j)=>{
      if(high===low)return original[j];
      const other=p.findIndex((o,index)=>index!==j&&o[0]===p[j][0]&&o[2]===p[j][2]&&o[1]!==p[j][1]);
      if(other<0)throw Error("UV split");
      const t=(v[1]-p[j][1])/(p[other][1]-p[j][1]);
      return original[j].map((n,index)=>Math.round((n+(original[other][index]-n)*t)*1e6)/1e6);
    });
    quads.push([k,a,s,q.flat(),qUV.flat()]);
   }
  }}
  counts[k]=[counts[k],quads.length-before];
 }
 if(all.size!==1271||quads.length!==251)throw Error(JSON.stringify({size:all.size,quads:quads.length,counts}));
 return {slots,quads,counts};
}
function emit(data){
 return "extends RefCounted\n# Generated by data/character_generate.js; edit integer voxel recipe there.\nconst VOXELS := 1271\nconst TRIANGLES := 502\nconst SLOTS = "+JSON.stringify(data.slots)+"\nconst QUADS = [\n"+data.quads.map(q=>"\t"+JSON.stringify(q)).join(",\n")+"\n]\n";
}
const fs = require("node:fs");
const path = require("node:path").join(__dirname, "..", "character_data.gd");
const value=emit(buildCharacter());
if(process.argv.includes("--check")) { if(fs.readFileSync(path,"utf8")!==value) throw Error("Stale character_data.gd"); console.log("CHARACTER_SOURCE_OK 1271 voxels 502 triangles"); }
else fs.writeFileSync(path,value);
