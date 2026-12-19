// Roda o tradutor da Engenhoca (Idiomas*.lua) fora do jogo, nas frases do caderno do chat.
// Uso: npm install (uma vez, nesta pasta)
//      python ler_caderno.py "<WTF>/Account/<conta>/SavedVariables/Engenhoca.lua" caderno.json
//      python -c "import json;D=json.load(open('caderno.json',encoding='utf-8'));json.dump([{'m':e['m'],'l':e.get('l'),'c':e.get('c')} for e in D['log'] if not str(e.get('c','')).startswith('eu')],open('in.json','w',encoding='utf-8'),ensure_ascii=False)"
//      node traduzir.js in.json saida.json    (SRC=<pasta> para comparar com outra versão dos .lua)
// roda o tradutor da Engenhoca (Idiomas*.lua) fora do jogo
const fengari=require('fengari');const {lua,lauxlib,lualib,to_luastring,to_jsstring}=fengari;
const fs=require('fs');const P=process.env.SRC||require('path').join(__dirname,'..','..')+'/';
const L=lauxlib.luaL_newstate();lualib.luaL_openlibs(L);
function run(code,name){ if(lauxlib.luaL_loadbuffer(L,to_luastring(code),null,to_luastring(name))!==0||lua.lua_pcall(L,0,lua.LUA_MULTRET,0)!==0){throw new Error(name+': '+to_jsstring(lua.lua_tostring(L,-1)))} }
run(`NS={L=setmetatable({},{__index=function(t,k) return k end}),C={},UI={},db={chat={gloss=true}},LANG='pt'}
issecretvalue=nil; time=os.time; GetTime=os.clock
UPD={}; function CreateFrame() local f={}; f.SetScript=function(self,k,fn) if k=='OnUpdate' then UPD[#UPD+1]={self,fn} end end; return setmetatable(f, {__index=function() return function() end end}) end
LOADMOD=function(src,name) local f=assert(load(src,name)); f('Engenhoca',NS) end`,'stub');
for(const f of ['IdiomasDados.lua','IdiomasGrande.lua','Idiomas.lua']){
  lua.lua_getglobal(L,to_luastring('LOADMOD'));
  lua.lua_pushstring(L,to_luastring(fs.readFileSync(P+f,'utf8')));lua.lua_pushstring(L,to_luastring('@'+f));
  if(lua.lua_pcall(L,2,0,0)!==0) throw new Error(f+': '+to_jsstring(lua.lua_tostring(L,-1)));
}
run(`NS.Lang.PrepBig('en_pt'); NS.Lang.PrepBig('es_pt'); NS.Lang.PrepBig('pt_en'); NS.Lang.PrepBig('pt_es'); for i=1,400 do for _,u in ipairs(UPD) do u[2](u[1]) end end`,'big');
const items=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));
run(`function TR(m,l) local ok,s=pcall(NS.Lang.Gloss,m,l); if ok then return (s:gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')) end return 'ERRO '..tostring(s) end
function DET(m) local ok,l=pcall(NS.Lang.Detect,m); return ok and l or nil end`,'fn');
const out=[];
for(const it of items){
  lua.lua_getglobal(L,to_luastring('DET'));lua.lua_pushstring(L,to_luastring(it.m));lua.lua_pcall(L,1,1,0);
  const det=lua.lua_isstring(L,-1)?to_jsstring(lua.lua_tostring(L,-1)):null;lua.lua_pop(L,1);
  const lang=it.l&&it.l!=='?'?it.l:det; let g=null;
  if(lang){lua.lua_getglobal(L,to_luastring('TR'));lua.lua_pushstring(L,to_luastring(it.m));lua.lua_pushstring(L,to_luastring(lang));lua.lua_pcall(L,2,1,0);g=to_jsstring(lua.lua_tostring(L,-1));lua.lua_pop(L,1);}
  out.push({m:it.m,l:lang,det,c:it.c,g});
}
fs.writeFileSync(process.argv[3],JSON.stringify(out,null,0));
console.log('ok',out.length);
