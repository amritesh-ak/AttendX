"""Independent exhaustive arithmetic cross-check (not a Dart execution)."""
count=0
for r in range(1,101):
    for p in range(21):
        for a in range(16):
            for u in range(6):
                t=p+a+u
                earned=max(0,100*p//r-t)
                assert earned==0 or 100*p>=r*(t+earned)
                assert 100*p<r*(t+earned+1)
                for f in range(16):
                    actual=max(0,min(f,(100-r)*(t+f)//100-a-u))
                    reference=max([0]+[b for b in range(f+1) if 100*(p+f-b)>=r*(t+f)])
                    assert actual==reference,(r,p,a,u,f,actual,reference)
                    count+=1
print(f'PASS: {count:,} arithmetic combinations')
