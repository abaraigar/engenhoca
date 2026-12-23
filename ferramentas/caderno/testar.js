// Roda o tradutor em uma lista de frases (para comparar antes/depois de mexer nos Idiomas*.lua).
// uso: node testar.js casos.json saida.json   (casos: [{m, k:'in'|'out'|'outes'}]; in = o que chega, com a etiqueta;
//      out/outes = o que você escreve, para inglês/espanhol). SRC=<pasta> roda outra versão dos .lua.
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
run(`local function clean(s) return (s:gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')) end
function ONE(m,k)
  if k=='out' or k=='outes' then local ok,s=pcall(NS.Lang.Translate,m,k=='outes' and 'es' or 'en'); if not ok then return 'ERRO '..tostring(s) end; return s and clean(s) or '(nada)' end
  local okd,l=pcall(NS.Lang.Detect,m); if not okd then return 'ERRO '..tostring(l) end
  if not l then return '-' end
  local ok,s=pcall(NS.Lang.Gloss,m,l); if not ok then return 'ERRO '..tostring(s) end
  return '['..l..'] '..clean(s) end`,'fn');
const items=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));const out=[];
for(const it of items){ lua.lua_getglobal(L,to_luastring('ONE'));lua.lua_pushstring(L,to_luastring(it.m));lua.lua_pushstring(L,to_luastring(it.k));
  if(lua.lua_pcall(L,2,1,0)!==0){out.push('ERRO '+to_jsstring(lua.lua_tostring(L,-1)));lua.lua_pop(L,1);continue}
  out.push(to_jsstring(lua.lua_tostring(L,-1)));lua.lua_pop(L,1);}
fs.writeFileSync(process.argv[3],JSON.stringify(out,null,0));console.log('ok',out.length);
