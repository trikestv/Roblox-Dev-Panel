# Le facteur de monde dans la simulation casse-t-il l'identite des 3 mondes ?
import math
def coups(pv,d):
    n=0
    while pv>0:
        pv-=d; n+=1
    return n
dmg=[1,2,3,4,5,6,8,12,30,60,150]
tot=0; ecart={2.2:0,4.5:0}; ecart_ceil={2.2:0,4.5:0}
for pv0 in range(1,3001):
    for d in dmg:
        if pv0/d>400: continue
        tot+=1
        ref=coups(pv0,d)
        for f in (2.2,4.5):
            if coups(pv0*f,d*f)!=ref: ecart[f]+=1
            if coups(math.ceil(pv0*f),d*f)!=ref: ecart_ceil[f]+=1
print("cas",tot,"coups differents, PV flottants",ecart,"PV arrondis ceil",ecart_ceil)
print(repr(10*2.2), repr(10*2.2-2*(5*2.2)), repr(3*4.5))
