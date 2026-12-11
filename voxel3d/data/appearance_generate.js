// Approved hair/beard voxel rows: y,z,16-bit X mask (bit i => x=i-8). 5 cm grid, +Z forward.
// Cell FNV64 and triangle counts pinned to the original approved JSON files.
const recipes = [
  [
    "h01",
    "Yana ayrılmış",
    164,
    234,
    "2b6f5913bd0eb0cb",
    "27,-4,7c0 28,-4,fe0 28,-3,1010 29,-4,fe0 29,-3,1010 29,-2,1010 29,-1,1010 29,3,860 30,-4,fe0 30,-3,1830 30,-2,1010 30,-1,1010 30,0,1010 30,2,820 30,3,c60 31,-3,fe0 31,-2,ff0 31,-1,ff0 31,0,1ff0 31,1,1ff0 31,2,fe0 31,3,fe0 32,-3,7c0 32,-2,fc0 32,-1,fe0 32,0,fe0 32,1,fe0 32,2,7e0 32,3,e0 33,-1,1e0 33,0,1e0 33,1,1e0 33,2,1c0"
  ],
  [
    "h02",
    "Kısa ve düzenli",
    89,
    152,
    "25c8b1722c673596",
    "29,-4,7c0 30,-4,7c0 30,-3,820 30,-2,1010 30,-1,1010 30,2,820 31,-4,fe0 31,-3,fe0 31,-2,1ff0 31,-1,1ff0 31,0,1ff0 31,1,fe0 31,2,fe0 32,-2,380 32,-1,7c0 32,0,7c0 32,1,380"
  ],
  [
    "h03",
    "Geri taranmış",
    146,
    214,
    "cb6dd4bc0bf38771",
    "28,-4,7c0 29,-4,7c0 29,-2,1010 29,-1,1010 30,-4,fe0 30,-3,1830 30,-2,1010 30,-1,1010 30,0,1010 30,2,820 31,-4,fe0 31,-3,1ff0 31,-2,1ff0 31,-1,1ff0 31,0,1ff0 31,1,1ff0 31,2,fe0 32,-3,380 32,-2,7c0 32,-1,7c0 32,0,7c0 32,1,7c0 32,2,780 32,3,780 33,-2,300 33,-1,380 33,0,780 33,1,780 33,2,300 33,3,780 34,0,300 34,1,300"
  ],
  [
    "h04",
    "Dağınık perçem",
    173,
    296,
    "b3caf8937ffe8e6",
    "28,-4,7c0 29,-4,7c0 29,-2,1010 29,-1,1010 29,0,1010 29,3,6c0 30,-4,fe0 30,-3,830 30,-2,1010 30,-1,1010 30,0,1010 30,1,1010 30,2,820 30,3,fe0 30,4,600 31,-4,fe0 31,-3,1ff0 31,-2,1ff0 31,-1,1ff0 31,0,1ff0 31,1,1ff0 31,2,1ff0 31,3,fe0 31,4,6c0 32,-3,380 32,-2,7c0 32,-1,fe0 32,0,fe0 32,1,7e0 32,2,7c0 32,4,c0 33,-2,180 33,-1,7c0 33,0,5c0 33,1,6c0 33,2,200 34,0,80"
  ],
  [
    "h05",
    "Ortadan ayrılmış",
    168,
    278,
    "746c2b7906f132d6",
    "28,-4,7c0 28,3,440 29,-4,7c0 29,-2,1010 29,-1,1010 29,0,1010 29,3,c60 30,-4,fe0 30,-3,1830 30,-2,1010 30,-1,1010 30,0,1010 30,1,1010 30,2,1830 30,3,ee0 30,4,c60 31,-4,fe0 31,-3,1ff0 31,-2,1ff0 31,-1,1ff0 31,0,1ff0 31,1,1ff0 31,2,1ff0 31,3,ee0 31,4,c60 32,-3,280 32,-2,6c0 32,-1,ee0 32,0,ee0 32,1,ee0 32,2,6c0 33,-2,280 33,-1,6c0 33,0,6c0 33,1,6c0"
  ],
  [
    "h06",
    "Topuzlu uzun saç",
    161,
    202,
    "14e9786d8a0fd552",
    "27,-4,7c0 28,-4,7c0 28,-2,1010 29,-6,380 29,-5,380 29,-4,fe0 29,-3,1010 29,-2,1010 29,-1,1010 30,-6,7c0 30,-5,380 30,-4,fe0 30,-3,1830 30,-2,1010 30,-1,1010 30,0,1010 30,2,820 31,-7,380 31,-6,7c0 31,-5,380 31,-4,fe0 31,-3,1ff0 31,-2,1ff0 31,-1,1ff0 31,0,1ff0 31,1,1ff0 31,2,fe0 32,-6,7c0 32,-5,380 32,-3,7c0 32,-2,7c0 32,-1,7c0 32,0,7c0 32,1,7c0"
  ],
  [
    "b01",
    "Klasik bıyık",
    3,
    12,
    "8ea28f5a4847fa81",
    "25,3,380"
  ],
  [
    "b02",
    "Geniş bıyık",
    7,
    28,
    "115c42275f2766eb",
    "24,3,440 25,3,7c0"
  ],
  [
    "b03",
    "Çene sakalı",
    6,
    24,
    "5e0f6f3566c874a7",
    "23,2,380 24,3,380"
  ],
  [
    "b04",
    "Keçi sakalı + bıyık",
    10,
    40,
    "42448692c6bb9a79",
    "22,3,100 23,2,380 23,3,380 25,3,380"
  ],
  [
    "b05",
    "Çene hattı sakalı",
    30,
    84,
    "603474100ae019ce",
    "23,2,380 23,3,380 24,2,440 24,3,440 25,-1,1010 25,0,1010 25,1,1010 25,2,1010 25,3,c60 26,-1,1010 26,0,1010 26,1,1010 26,2,1010"
  ],
  [
    "b06",
    "Kısa tam sakal",
    31,
    94,
    "4ec479eec1e71e38",
    "23,2,380 23,3,380 24,2,440 24,3,6c0 25,0,1010 25,1,1010 25,2,1010 25,3,fe0 26,0,1010 26,1,1010 26,2,1010"
  ],
  [
    "b07",
    "Uzun sivri sakal",
    38,
    142,
    "b53ecaa06aa01755",
    "21,3,100 22,2,100 22,3,380 23,2,380 23,3,7c0 24,2,440 24,3,6c0 25,0,1010 25,1,1010 25,2,1010 25,3,fe0 26,0,1010 26,1,1010 26,2,1010"
  ],
  [
    "b08",
    "Geniş gür sakal",
    48,
    130,
    "af92bc460b6fb3cc",
    "21,3,380 22,3,7c0 23,2,380 23,3,7c0 23,4,7c0 24,2,440 24,3,ee0 25,0,1010 25,1,1010 25,2,1010 25,3,fe0 26,0,1010 26,1,1010 26,2,1010"
  ]
];
function generate(recipes){
 const cmp=(a,b)=>a[0]-b[0]||a[1]-b[1]||a[2]-b[2],models={},sets={};
 for(const [id,name,count,tri,hash,rows] of recipes){
  const cells=[];for(const row of rows.split(" ")){const [y,z,m]=row.split(",");for(let i=0;i<16;i++)if(parseInt(m,16)&(1<<i))cells.push([i-8,+y,+z]);}
  cells.sort(cmp);let h=0xcbf29ce484222325n;for(const c of cells)for(const v of c)h=BigInt.asUintN(64,(h^BigInt(v+64))*0x100000001b3n);
  const set=new Set(cells.map(c=>c.join(",")));sets[id]=set;
  if(set.size!==count||h.toString(16)!==hash)throw Error("cell source mismatch "+id);
  const planes=new Map();
  for(const c of cells)for(let a=0;a<3;a++)for(const s of [-1,1]){let d=c.slice();d[a]+=s;if(set.has(d.join(",")))continue;let uv=[0,1,2].filter(i=>i!==a),k=[a,s,c[a]+(s===1?1:0)].join(",");if(!planes.has(k))planes.set(k,new Map());const p=[c[uv[0]],c[uv[1]]];planes.get(k).set(p.join(","),p);}
  let quads=[];
  for(const [a,s,p] of [...planes.keys()].map(k=>k.split(",").map(Number)).sort(cmp)){
   const m=planes.get([a,s,p].join(",")),[u,v]=[0,1,2].filter(i=>i!==a);
   while(m.size){const [x,y]=[...m.values()].sort((a,b)=>a[1]-b[1]||a[0]-b[0])[0];let w=1,hh=1;while(m.has([x+w,y].join(",")))w++;while(Array.from({length:w},(_,i)=>m.has([x+i,y+hh].join(","))).every(Boolean))hh++;
    for(let i=0;i<w;i++)for(let j=0;j<hh;j++)m.delete([x+i,y+j].join(","));
    let pts=[[x,y],[x+w,y],[x+w,y+hh],[x,y+hh]].map(([i,j])=>{let c=[0,0,0];c[a]=p;c[u]=i;c[v]=j;return c;});
    if((a===1?-1:1)*s<0)pts=[pts[0],pts[3],pts[2],pts[1]];
    let n=[0,0,0];n[a]=s;quads.push([...n,...pts.flat()]);
   }
  }
  if(quads.length*2!==tri)throw Error("triangle mismatch "+id+" "+quads.length*2);
  models[id]={name,count,tri,quads};
 }
 for(const h of Object.keys(sets).filter(x=>x[0]==="h"))for(const b of Object.keys(sets).filter(x=>x[0]==="b"))for(const c of sets[b])if(sets[h].has(c))throw Error("accessory overlap");
 return "extends RefCounted\n# Generated by data/appearance_generate.js. Do not edit quads.\nconst MODELS = {\n"+Object.entries(models).map(([id,m])=>"\t"+JSON.stringify(id)+": {\"name\":"+JSON.stringify(m.name)+",\"count\":"+m.count+",\"tri\":"+m.tri+",\"quads\":[\n"+m.quads.map(q=>"\t\t"+JSON.stringify(q)).join(",\n")+"\n\t]}").join(",\n")+"\n}\n";
}
const fs=require("node:fs"), p=require("node:path").join(__dirname,"..","appearance_data.gd");
const out=generate(recipes);
if(process.argv.includes("--check")){if(fs.readFileSync(p,"utf8")!==out)throw Error("stale appearance data");console.log("APPEARANCE_SOURCE_OK 6 hair / 8 beard / all cell hashes and triangles");}else fs.writeFileSync(p,out);
