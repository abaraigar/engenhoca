// Testa o tradutor portugues -> ingles fora do jogo. Uso, nesta pasta: SHOW=all node testar.js frases.json saida.json
// "X" na linha = a previa nao apareceria; ?? = palavra que ficou sem traducao.
const fengari=require(process.env.FG||'fengari');const {lua,lauxlib,lualib,to_luastring,to_jsstring}=fengari;const fs=require('fs');const P=process.env.SRC||__dirname+"/../../..";
const L=lauxlib.luaL_newstate();lualib.luaL_openlibs(L);
function run(code,name){ if(lauxlib.luaL_loadbuffer(L,to_luastring(code),null,to_luastring(name))!==0||lua.lua_pcall(L,0,lua.LUA_MULTRET,0)!==0){throw new Error(name+': '+to_jsstring(lua.lua_tostring(L,-1)))} }
run(`NS={L=setmetatable({},{__index=function(t,k) return k end}),C={},UI={},db={chat={gloss=true}},LANG='pt'}
issecretvalue=nil; time=os.time; GetTime=os.clock
UPD={}; function CreateFrame() local f={}; f.SetScript=function(self,k,fn) if k=='OnUpdate' then UPD[#UPD+1]={self,fn} end end; return setmetatable(f, {__index=function() return function() end end}) end
LOADMOD=function(src,name) local f=assert(load(src,name)); f('Engenhoca',NS) end`,'stub');
for(const f of ['IdiomasDados.lua','IdiomasGrande.lua','Idiomas.lua']){lua.lua_getglobal(L,to_luastring('LOADMOD'));lua.lua_pushstring(L,to_luastring(fs.readFileSync(P+'/'+f,'utf8')));lua.lua_pushstring(L,to_luastring('@'+f));if(lua.lua_pcall(L,2,0,0)!==0)throw new Error(f+': '+to_jsstring(lua.lua_tostring(L,-1)));}
run(`for _,d in ipairs{'en_pt','es_pt','pt_en','pt_es'} do NS.Lang.PrepBig(d) end; for i=1,400 do for _,u in ipairs(UPD) do u[2](u[1]) end end`,'big');
run(`function ONE(m)
 local LG=NS.Lang; local det=LG.Detect(m)
 LG.lastError=nil; local ok,r,v,k=pcall(LG.Translate,m,'en'); if not ok then return 'ERRO '..tostring(r) end
 if LG.lastError then return 'ERRO '..tostring(LG.lastError) end; local unk={} ; for x in (v or ''):gmatch('|cff8a8a8a(.-)|r') do unk[#unk+1]=x end
 local function B(s) return (s:lower():gsub(LG.PUNCT,''):gsub('%s+',' ')) end
 local shown = LG.Preview and (LG.Preview(m,'en')~=nil) 
 if not LG.Preview then shown = r and det~='en' and (k or 0)>0 and B(r)~=B(m) end
 return (r or '')..'\\t'..(shown and '1' or '0')..'\\t'..(det or '-')..'\\t'..table.concat(unk,',') end`,'fn');
const items=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));const out=[];const t0=Date.now();
for(const it of items){const m=Array.isArray(it)?it[0]:(it.m||it);lua.lua_getglobal(L,to_luastring('ONE'));lua.lua_pushstring(L,to_luastring(m));
 if(lua.lua_pcall(L,1,1,0)!==0){out.push({m,res:'ERRO '+to_jsstring(lua.lua_tostring(L,-1))});lua.lua_pop(L,1);continue}
 const [res,s,d,u]=to_jsstring(lua.lua_tostring(L,-1)).split('\t');lua.lua_pop(L,1);out.push({m,res,shown:s==='1',det:d,unk:u});}
fs.writeFileSync(process.argv[3],JSON.stringify(out));
const w=out.filter(o=>o.unk).length,ns=out.filter(o=>!o.shown).length;console.log('frases',out.length,'sem previa',ns,'com palavra sem traducao',w,'erros',out.filter(o=>/^ERRO/.test(o.res)).length,'ms/frase',((Date.now()-t0)/out.length).toFixed(1));
if(process.env.SHOW)for(const o of out)if(process.env.SHOW==='all'||!o.shown||o.unk)console.log((o.shown?' ':'X')+(o.det)+' | '+o.m+' => '+o.res+(o.unk?'   ??'+o.unk:''));
