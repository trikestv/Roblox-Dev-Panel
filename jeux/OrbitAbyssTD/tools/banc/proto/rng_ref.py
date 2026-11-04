# Reference xoshiro128** en Python pour comparer au PRNG Luau
M=0xffffffff
def rotl(x,k): return ((x<<k)&M)|(x>>(32-k))
def gen(s,n):
    out=[]
    for _ in range(n):
        r=(rotl((s[1]*5)&M,7)*9)&M
        t=(s[1]<<9)&M
        s[2]^=s[0]; s[3]^=s[1]; s[1]^=s[2]; s[0]^=s[3]; s[2]^=t; s[3]=rotl(s[3],11)
        out.append(r)
    return out
print(gen([1,2,3,4],6))
s=[0x9E3779B9,0x243F6A88,0xB7E15162,0xDEADBEEF]
print(gen(s,3))
