from pathlib import Path
# Bracket scanner understands Dart interpolated strings and raw/triple quoted strings.
def check(text):
    n=len(text); i=0; stack=[]
    def code(stop=None):
        nonlocal i
        while i<n:
            c=text[i]
            if stop and c==stop:
                i+=1;return
            if text.startswith('//',i):
                j=text.find('\n',i+2);i=n if j<0 else j;continue
            if text.startswith('/*',i):
                depth=1;i+=2
                while i<n and depth:
                    if text.startswith('/*',i):depth+=1;i+=2
                    elif text.startswith('*/',i):depth-=1;i+=2
                    else:i+=1
                assert depth==0, 'unclosed comment';continue
            raw=c in 'rR' and i+1<n and text[i+1] in '\"\''
            if raw:i+=1;c=text[i]
            if c in '\"\'':
                q=c*3 if text.startswith(c*3,i) else c;i+=len(q)
                while i<n:
                    if text.startswith(q,i):i+=len(q);break
                    if not raw and text[i]=='\\':i+=2;continue
                    if not raw and text.startswith('${',i):i+=2;code('}');continue
                    i+=1
                else:raise AssertionError('unclosed string')
                continue
            if c in '([{':
                opening=i
                i+=1
                try:code(dict(zip('([{',')]}'))[c])
                except AssertionError as e: raise AssertionError(str(e)+f' | opened {c} at line {text[:opening].count(chr(10))+1}') from None
                continue
            if c in ')]}':raise AssertionError(f'unexpected {c} at line {text[:i].count(chr(10))+1}; expected {stop}')
            i+=1
        assert stop is None,f'missing {stop}'
    code()
for p in Path('.').rglob('*.dart'):
    try:check(p.read_text())
    except AssertionError as e: print(p,e);raise
print('PASS: interpolation-aware delimiter scan of all Dart sources (not syntax/type checking)')
