# Formule du niveau : verifie DPS exact, cadence, part qui passe l'armure
M=[1,1.7,3.0,5.4,9.3,18.3]
G={'Starter':(4,.6,.5,0),'Rapide':(2,.15,.3,0),'Sniper':(30,3.0,.8,0),'Zone':(12,1.8,.6,0),'Lourde':(60,2.5,.8,.5),'Anti-air':(6,.5,.5,0),'Chaine':(8,1.2,.6,0),'Legendaire':(150,1.5,.6,0)}
CMIN=.05
PLAN=.2
def stat(g,m,b=0):
    d0,c0,p,ig=g
    cv=c0/(m**(1-p)*(1+b)); c=max(CMIN,cv); d=d0*m*(1+b)*(c/c0)
    return d,c
for a0 in (3,8):
  print("--- armure A0 =",a0,"plancher",PLAN)
  for nom,g in G.items():
    ligne=[]
    for n,v in ((0,1),(3,20),(5,20),(5,40)):
        d,c=stat(g,M[n]); A=a0*1.06**(v-1)*(1-g[3]); net=max(PLAN*d,d-A)
        ligne.append(f"N{n} v{v}: {d:.1f}/{1/c:.1f}t/s {100*net/d:.0f}%")
    print(f"{nom:10}", " | ".join(ligne))
d,c=stat(G['Rapide'],18.3); print("Rapide N5", d,c, d/c, 2/.15*18.3)
d,c=stat(G['Rapide'],18.3,.30); print("Rapide N5 Support 30%", d,c, d/c, 2/.15*18.3*1.3)
d,c=stat(G['Starter'],18.3,.30); print("Starter N5 Support 30%", d,c,d/c, 4/.6*18.3*1.3)
print("Variante CON-15 Rapide cadence x2:", 2*18.3/2, 1/(.15/2))
