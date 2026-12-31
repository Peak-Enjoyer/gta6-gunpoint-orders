# Offline check: strings, brackets and block ends match, and every name used is defined somewhere.
import re,sys,builtins
KNOWN=set('vise require math string table buffer bit32 pcall type tostring tonumber ipairs pairs next select error assert setmetatable utf8 os self'.split())
KW=set('and break do else elseif end false for function if in local nil not or repeat return then true until while continue'.split())
for p in sys.argv[1:]:
    s=open(p,encoding='utf-8').read(); toks=[]; i=0; line=1
    while i<len(s):
        c=s[i]
        if c=='\n': line+=1; i+=1
        elif c.isspace(): i+=1
        elif s.startswith('--',i): j=s.find('\n',i); i=len(s) if j<0 else j
        elif c in '"\'':
            j=i+1
            while s[j]!=c:
                assert s[j]!='\n',(p,line,'open string'); j+=2 if s[j]=='\\' else 1
            toks.append(('str','',line)); i=j+1
        else:
            m=re.compile(r'[A-Za-z_]\w*|0[xX][0-9A-Fa-f]+|\d+\.?\d*|\.\.\.|\.\.=?|[-+*/%^]=|[=~<>]=|.').match(s,i)
            toks.append(('id' if re.match(r'[A-Za-z_]',m[0]) else 'op',m[0],line)); i=m.end()
    st=[]; pair={')':'(',']':'[','}':'{'}; bad=[]; pend=0
    for n,(k,t,l) in enumerate(toks):
        if k=='op':
            if t in '([{': st.append((t,l))
            elif t in pair:
                if not st or st[-1][0]!=pair[t]: bad.append((l,'bracket',t,st[-1:])); break
                st.pop()
        elif k=='id':
            if t in('for','while'): pend+=1; st.append((t,l))
            elif t=='do':
                if st and st[-1][0] in('for','while'): st[-1]=('loop',st[-1][1])
                else: st.append(('do',l))
            elif t in('function','if','repeat'): st.append((t,l))
            elif t=='end':
                if not st or st[-1][0] not in('loop','do','function','if'): bad.append((l,'end',st[-1:])); break
                st.pop()
            elif t=='until': st.pop()
    names=set(re.findall(r'\blocal\s+(?:function\s+)?([\w, ]+)',s)); d=set(KNOWN)
    for x in names: d|=set(re.findall(r'\w+',x))
    for x in re.findall(r'function[^(\n]*\(([^)]*)\)',s)+re.findall(r'\bfor\s+([\w, ]+?)\s*(?:in|=)',s): d|=set(re.findall(r'\w+',x))
    first={}
    for n,(k,t,l) in enumerate(toks):
        if k=='id' and t not in KW and t not in d:
            prev=toks[n-1][1] if n else ''; nxt=toks[n+1][1] if n+1<len(toks) else ''
            if prev in('.',':') or (nxt=='=' and prev in('{',',')): continue
            first.setdefault(t,l)
    # a local used above the line it is defined on (top level only)
    top={m[1]:s.count('\n',0,m.start())+1 for m in re.finditer(r'^local (?:function )?(\w+)',s,re.M)}
    early=sorted({(l,t) for n,(k,t,l) in enumerate(toks) if k=='id' and t in top and l<top[t] and toks[n-1][1] not in('.',':') and not(toks[n+1][1]=='=' and toks[n-1][1] in('{',','))})
    print(p,'| tokens',len(toks),'| open at end:',st[:3],'| problems:',bad[:3],'| undefined:',first,'| used early:',early[:12])
