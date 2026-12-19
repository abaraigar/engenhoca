# Lê o caderno do chat (EngenhocaDB.chat.log e .unknown) do SavedVariables e grava em JSON.
# Uso: python ler_caderno.py "<...>/SavedVariables/Engenhoca.lua" caderno.json
import sys,re,json
t=open(sys.argv[1],encoding='utf-8',errors='replace').read()
n=t.find('["notebook"] = true')
# chat table start: last '["chat"] = {' before notebook
c=t.rfind('["chat"] = {',0,n)
# match braces to get chat block
def block(s,i):
    j=s.find('{',i);d=0;k=j;inq=False
    while k<len(s):
        ch=s[k]
        if inq:
            if ch=='\\':k+=2;continue
            if ch=='"':inq=False
        else:
            if ch=='"':inq=True
            elif ch=='{':d+=1
            elif ch=='}':
                d-=1
                if d==0:return s[j:k+1]
        k+=1
chat=block(t,c)
lg=block(chat,chat.find('["log"] = {'))
ents=re.findall(r'\{\n((?:\["[a-z]"\] = (?:"(?:[^"\\]|\\.)*"|-?\d+),\n)+)\}',lg)
out=[]
for e in ents:
    d={}
    for k,v in re.findall(r'\["([a-z])"\] = ("(?:[^"\\]|\\.)*"|-?\d+)',e):
        d[k]=json.loads(v.replace('\\\n','\\n')) if v.startswith('"') else int(v)
    out.append(d)
un=block(chat,chat.find('["unknown"] = {'))
unk={}
for lang in ('en','es','pt'):
    i=un.find('["%s"] = {'%lang)
    if i<0: continue
    b=block(un,i)
    unk[lang]=sorted(((w,int(n)) for w,n in re.findall(r'\["((?:[^"\\]|\\.)*)"\] = (\d+)',b)),key=lambda x:-x[1])
json.dump({'log':out,'unknown':unk},open(sys.argv[2],'w',encoding='utf-8'),ensure_ascii=False)
print(len(out),{k:len(v) for k,v in unk.items()})
