"""Legge i tracciati vettoriali di una pagina PDF già decompressa (content stream), per estrarre
le curve dai datasheet. Senza argomenti di stile: elenca ogni tracciato con i suoi limiti; poi si
convertono le coordinate con gli assi del grafico (così sono nati i CSV in Scripts/filmdata).
Uso: python3 pdf_paths.py <stream.txt>"""
import re,sys
def parse(fn):
    d=open(fn,'rb').read().decode('latin1')
    d=re.sub(r'\((?:\\.|[^\\()])*\)',' ',d)
    st=[];ops=[];ctm=(1,0,0,1,0,0);stack=[];subs=[];cur=None;out=[]
    def mul(m,n): a,b,c,d_,e,f=m;A,B,C,D,E,F=n; return(a*A+b*C,a*B+b*D,c*A+d_*C,c*B+d_*D,e*A+f*C+E,e*B+f*D+F)
    def T(x,y): a,b,c,d_,e,f=ctm; return(a*x+c*y+e,b*x+d_*y+f)
    def bez(p,q,r,s): return[tuple((1-t)**3*p[k]+3*(1-t)**2*t*q[k]+3*(1-t)*t*t*r[k]+t**3*s[k] for k in(0,1)) for t in[i/12 for i in range(1,13)]]
    for t in re.findall(r'[-+]?\d*\.?\d+|[A-Za-z\'"*]+|/[^\s]+|<<|>>|[\[\]<>]',d):
        try: st.append(float(t)); continue
        except ValueError: pass
        n=st; st=[]
        if t=='q': stack.append(ctm)
        elif t=='Q' and stack: ctm=stack.pop()
        elif t=='cm' and len(n)>=6: ctm=mul(n[-6:],ctm)
        elif t=='m' and len(n)>=2: subs.append([T(*n[-2:])]); raw=n[-2:]
        elif t=='l' and subs: subs[-1].append(T(*n[-2:]))
        elif t in'cvy' and len(t)==1 and subs and len(n)>=4:
            p=subs[-1][-1]
            if t=='c': q,r,s=T(*n[-6:-4]),T(*n[-4:-2]),T(*n[-2:])
            elif t=='v': q,r,s=p,T(*n[-4:-2]),T(*n[-2:])
            else: q,s=T(*n[-4:-2]),T(*n[-2:]); r=s
            subs[-1]+=bez(p,q,r,s)
        elif t=='re' and len(n)>=4: x,y,w,h=n[-4:]; subs.append([T(x,y),T(x+w,y),T(x+w,y+h),T(x,y+h),T(x,y)])
        elif t in('S','s'): out+=subs; subs=[]
        elif t in('f','F','f*','B','b','n','B*','b*'): 
            if t[0] in'Bb': out+=subs
            subs=[]
    return out
if __name__=='__main__':
    for i,p in enumerate(parse(sys.argv[1])):
        xs=[q[0] for q in p]; ys=[q[1] for q in p]
        print(i,len(p),'x %.2f..%.2f y %.2f..%.2f'%(min(xs),max(xs),min(ys),max(ys)),'start %.1f,%.1f end %.1f,%.1f'%(*p[0],*p[-1]))
