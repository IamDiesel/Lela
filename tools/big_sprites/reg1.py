from reg import *
D=[f for f in SHEETS if f.startswith(('kart_drivers_final','lola_kart_drivers_3x2')) or any(k in f for k in('astronauten','freier_dobby','gentleman','muay','kaeptn','kaiser_ente','rennfahrer','super_kiddo','boy_gamer','boy_kart','chibi_girl_racer_turn','girl_kungfu'))]
KA=[f for f in SHEETS if any(k in f for k in('karts_front_sheet','saug_jet','traum_rakete','lachs_wagen'))]
P={'boy':'boy_podium','girl':'chibi_girl_podium','orange':'oranger_kater','peng_m':'herr_pinguin_win'}
ids='lola snuggles fox duck orange baby dobby peng_m peng_f girl boy'.split()
T=[(f'drv_{i}{s}_front',D) for i in ids for s in('','_skin')]+[(f'body_{k}_front',KA) for k in 'classic zoomie karton buggy cart sauger rocket'.split()]+[(f'podium_{k}_win_a',[f for f in SHEETS if f.startswith(v)]) for k,v in P.items()]
def go(t):
    n,sh=t; a=spr(n); m=cv2.erode((a[...,3]>200).astype(np.uint8),np.ones((3,3)))>0; o={'all':register(a,m,sh,2)}
    if n.startswith('drv'):
        ys=np.nonzero(m.any(1))[0]; yy=np.arange(96)[:,None]
        o['top']=register(a,m&(yy<ys.min()*.5+ys.max()*.5),sh,2); o['bot']=register(a,m&(yy>ys.min()*.3+ys.max()*.7),sh,2)
    return n,o
if __name__=='__main__':
    R={}
    with Pool(4) as po:
        for n,o in po.imap_unordered(go,T):
            R[n]=o; print(n,' | '.join(f"{k}: "+', '.join(f"{e} {f[:16]}" for e,f,_ in v[:2]) for k,v in o.items()),flush=True); json.dump(R,open('reg1.json','w'))
