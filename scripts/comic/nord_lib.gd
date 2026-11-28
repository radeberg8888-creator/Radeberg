extends "res://scripts/comic/sued_lib.gd"
# Obere Kartenhälfte (alles außer Comic-Stadt und Süden): Stadtband Nord + Oststadt + Sonnenhügel, Landstraßen und Autobahn-Ring,
# Gefängnis, Militärflugplatz, Wüstenflugplatz, Staubwinkel (Redneck-Trailerdorf), Farm, Wüste, Nordbucht.
# Anders als der Süden ist das Gelände hier hügelig: Straßen, Gehwege und Grundstücke folgen einer geglätteten Höhe (HS),
# Grundstücke werden terrassiert, Landstraßen/Autobahn bekommen ein eigenes Längsprofil und schneiden sich ins Gelände.
const H0:=7.0
var GX0:float;var GZ0:float;var GNX:int;var GNZ:int
var HS:PackedFloat32Array      # geglättete Höhe (Welt)
var TH:PackedFloat32Array      # Zielhöhe Gelände (NAN = Original)
var NAT:PackedFloat32Array
var KLASSE:PackedByteArray     # Stil aus Originalhäusern: 0 nichts, 1 wohn, 2 hoch, 3 ghetto
var STADT:PackedByteArray      # Zelle nahe einer Stadtstraße
var SUED_RW:Rect2
var SU=null                    # Süd-Generator (für Abstände zu dessen Straßen/Bebauung)
var AUSW_W:Rect2=Rect2()       # Comic-Innenstadt (Welt)
const ORTE:={"knast":[Vector2(2000,-5050),340.0],"militaer":[Vector2(-2600,-5450),700.0],"wflug":[Vector2(600,-5265),520.0],
	"redneck":[Vector2(1750,-5950),420.0],"farm":[Vector2(1950,-7750),650.0]}
var TERR:=[]   # [Rect-Ecken (4 x Vector2 Welt), Höhe]

func _init(lib,ghetto_lib,kit_lib,gelaende):
	super(lib,ghetto_lib,kit_lib,gelaende);rng.seed=4711

# ---------------- Raster ----------------
func _ix(x:float)->int:return int(round((x-GX0)/MST))
func _kz(z:float)->int:return int(round((z-GZ0)/MST))
func hs_welt(x:float,z:float)->float:
	var fx=(x-GX0)/MST;var fz=(z-GZ0)/MST;var i=int(floor(fx));var k=int(floor(fz))
	i=clamp(i,0,GNX-2);k=clamp(k,0,GNZ-2);var tx=clamp(fx-i,0.0,1.0);var tz=clamp(fz-k,0.0,1.0)
	var a=HS[k*GNX+i];var b=HS[k*GNX+i+1];var c=HS[(k+1)*GNX+i];var d=HS[(k+1)*GNX+i+1]
	return lerp(lerp(a,b,tx),lerp(c,d,tx),tz)
func hy(pl:Vector2)->float:   # lokale Höhe (relativ zu H0) aus HS
	var w=pl+C;return hs_welt(w.x,w.y)-H0
func ny(pl:Vector2)->float:   # Originalgelände lokal
	var w=pl+C;return G0._nat(w.x,w.y)-H0

func maske_bauen(rect_welt:Rect2,aus_welt:Array):
	var t0=Time.get_ticks_msec()
	SUED_RW=aus_welt[1]
	GX0=G0.X0;GZ0=G0.Z0;GNX=G0.rx;GNZ=G0.rz;MST=10.0
	MX0=GX0;MZ0=GZ0;MNX=GNX;MNZ=GNZ
	var N=GNX*GNZ
	NAT=G0._nh.duplicate()
	HS=NAT.duplicate()
	for j in N:HS[j]=max(HS[j],0.5)
	for durch in 3:_blur(HS,4)
	TH=PackedFloat32Array();TH.resize(N);TH.fill(NAN)
	WASSER=PackedByteArray();WASSER.resize(N);MASKE=PackedByteArray();MASKE.resize(N)
	var dist=PackedInt32Array();dist.resize(N);dist.fill(99999);var q=[]
	for j in N:
		if NAT[j]<1.0:WASSER[j]=1;dist[j]=0;q.append(j)
	_bfs(dist,q,4)
	# Stadtzellen: nahe einer Stadtstraße der Originalkarte (wird in laden() gefüllt) -> dort bebaubar
	STADT=PackedByteArray();STADT.resize(N)
	KLASSE=PackedByteArray();KLASSE.resize(N)
	_WD=dist
	plateaus()
	print("NORD Raster ",GNX,"x",GNZ," ",Time.get_ticks_msec()-t0," ms")
var _WD:PackedInt32Array
func _bfs(dist:PackedInt32Array,q:Array,maxd:int):
	var h=0
	while h<q.size():
		var j=q[h];h+=1;var i=j%GNX;var k=j/GNX;var nd=dist[j]+1
		if nd>maxd:continue
		if i>0 and dist[j-1]>nd:dist[j-1]=nd;q.append(j-1)
		if i<GNX-1 and dist[j+1]>nd:dist[j+1]=nd;q.append(j+1)
		if k>0 and dist[j-GNX]>nd:dist[j-GNX]=nd;q.append(j-GNX)
		if k<GNZ-1 and dist[j+GNX]>nd:dist[j+GNX]=nd;q.append(j+GNX)
func _blur(A:PackedFloat32Array,r:int):
	var B=PackedFloat32Array();B.resize(A.size())
	var n=2*r+1
	for k in GNZ:
		var s=0.0;var base=k*GNX
		for i in range(-r,r+1):s+=A[base+clamp(i,0,GNX-1)]
		for i in GNX:
			B[base+i]=s/n
			s+=A[base+min(i+r+1,GNX-1)]-A[base+max(i-r,0)]
	for i in GNX:
		var s=0.0
		for k in range(-r,r+1):s+=B[clamp(k,0,GNZ-1)*GNX+i]
		for k in GNZ:
			A[k*GNX+i]=s/n
			s+=B[min(k+r+1,GNZ-1)*GNX+i]-B[max(k-r,0)*GNX+i]
func _ausgenommen(w:Vector2)->bool:
	if SUED_RW.has_point(w):return true
	for a in AUS:
		if a.has_point(w-C):return true
	return false

# ---------------- Straßen ----------------
const STADT_TYPEN:=["strasse","allee","gasse"]
const LAND_TYPEN:=["land","autobahn","rampe","piste"]
func laden(datei:String,rect_lokal:Rect2,aus:Array):
	RECT=rect_lokal;AUS=aus
	var d=JSON.parse_string(FileAccess.get_file_as_string(datei))
	# Klassen-Raster aus Originalhäusern (nächstes Haus bis 90 m)
	var kd=PackedInt32Array();kd.resize(GNX*GNZ);kd.fill(99999);var q=[]
	for h in d.houses:
		var i=_ix(h[0]);var k=_kz(h[1])
		if i<0 or k<0 or i>=GNX or k>=GNZ:continue
		var j=k*GNX+i;KLASSE[j]={"w":1,"h":2,"g":3}[h[2]];kd[j]=0;q.append(j)
	var hh=0
	while hh<q.size():
		var j=q[hh];hh+=1;var i=j%GNX;var k=j/GNX;var nd=kd[j]+1
		if nd>9:continue
		for jj in [j-1,j+1,j-GNX,j+GNX]:
			if jj<0 or jj>=GNX*GNZ:continue
			if kd[jj]>nd:kd[jj]=nd;KLASSE[jj]=KLASSE[j];q.append(jj)
	# Stadtstraßen rastern -> Stadtzellen (bis 70 m) -> Maske
	var sd=PackedInt32Array();sd.resize(GNX*GNZ);sd.fill(99999);var q2=[]
	for r in d.roads:
		if not r.typ in STADT_TYPEN:continue
		var P=r.P
		for a in P.size()-1:
			var A=Vector2(P[a][0],P[a][1]);var B=Vector2(P[a+1][0],P[a+1][1]);var Lg=A.distance_to(B);var s=0.0
			while s<=Lg:
				var p=A.lerp(B,s/max(Lg,0.01));var i=_ix(p.x);var k=_kz(p.y)
				if i>=0 and k>=0 and i<GNX and k<GNZ and sd[k*GNX+i]!=0:sd[k*GNX+i]=0;q2.append(k*GNX+i)
				s+=5.0
	_bfs(sd,q2,7)
	for j in GNX*GNZ:
		if sd[j]>7 or WASSER[j]==1 or _WD[j]<3:continue
		var i=j%GNX;var k=j/GNX;var w=Vector2(GX0+i*MST,GZ0+k*MST)
		if _ausgenommen(w):continue
		# zu steil?
		if i>0 and k>0 and i<GNX-1 and k<GNZ-1:
			var gx=(HS[j+1]-HS[j-1])/(2*MST);var gz=(HS[j+GNX]-HS[j-GNX])/(2*MST)
			if sqrt(gx*gx+gz*gz)>0.2:continue
		STADT[j]=1;MASKE[j]=1
	# Doppelte Straßen aus den Kartendaten weglassen: eine Straße, die über weite Strecken auf/neben einer längeren
	# liegt (Berg: zwei Landstraßen übereinander im selben Einschnitt -> Wände, Rampen, Splitter), wird nicht gebaut
	var roads_neu=_doppelte_schneiden(d.roads)
	# Straßen übernehmen
	for r in roads_neu:
		var P=PackedVector2Array()
		for p in r.P:P.append(Vector2(p[0],p[1])-C)
		if r.typ in ["runway","taxi"]:
			for st in _stuecke_frei(P):SONDER.append({"P":_duenn(st),"w":float(r.w)*(0.5),"typ":r.typ})
			continue
		if r.typ in STADT_TYPEN:
			for st in _stuecke(P,true):_neu_n(st,r.typ,true)
		elif r.typ in LAND_TYPEN:
			for st in _stuecke_frei(P):_neu_n(st,r.typ,false)
	_raster_sperren()
	_enden_verbinden()
	_belag_bestimmen()
	_ueberlappungen_melden()
	_knoten_angleichen()
	print("NORD Straßen ",ROADS.size()," Sonder ",SONDER.size())

# Doppelte Abschnitte: Läuft eine Straße über mehr als 60 m deckungsgleich neben einer längeren (Kartendaten: zwei
# Landstraßen im selben Berg-Einschnitt, doppelte Stadtstraßen), wird dieser Abschnitt bei der kürzeren herausgeschnitten.
# Die Reststücke enden an der längeren Straße und werden dort wie Einmündungen angeschlossen.
func _doppelte_schneiden(roads:Array)->Array:
	var gr={};var lang=[]
	for ri in roads.size():
		var P=roads[ri].P;var lg=0.0
		for a in P.size()-1:
			var A=Vector2(P[a][0],P[a][1]);var B=Vector2(P[a+1][0],P[a+1][1]);lg+=A.distance_to(B)
			var k=Vector2i(int(floor(A.x/25.0)),int(floor(A.y/25.0)))
			if not gr.has(k):gr[k]=[]
			gr[k].append(Vector2i(ri,a))
		lang.append(lg)
	var aus=["autobahn","rampe","runway","taxi","schiene"]
	var neu=[];var n_schnitt=0;var m_weg=0.0
	for ri in roads.size():
		var r=roads[ri]
		if r.typ in aus or r.P.size()<2:neu.append(r);continue
		var P=r.P;var drauf=[]
		for a in P.size():
			var p=Vector2(P[a][0],P[a][1]);var k0=Vector2i(int(floor(p.x/25.0)),int(floor(p.y/25.0)));var ja=false
			for dx in range(-1,2):
				for dz in range(-1,2):
					if ja:break
					for sg in gr.get(k0+Vector2i(dx,dz),[]):
						var o=sg.x
						if o==ri or roads[o].typ in aus or lang[o]<lang[ri]:continue
						var Q=roads[o].P;var C1=Vector2(Q[sg.y][0],Q[sg.y][1]);var D1=Vector2(Q[sg.y+1][0],Q[sg.y+1][1])
						var tt=clamp((p-C1).dot(D1-C1)/max((D1-C1).length_squared(),0.0001),0.0,1.0)
						if p.distance_to(C1.lerp(D1,tt))<(float(r.w)+float(roads[o].w))*1.2:ja=true;break
			drauf.append(ja)
		# Läufe ≥ 60 m markieren
		var schneiden=[];var a0=-1
		for a in P.size()+1:
			var ja=a<P.size() and drauf[a]
			if ja and a0<0:a0=a
			if not ja and a0>=0:
				var lg=0.0
				for b in range(a0,a-1):lg+=Vector2(P[b][0],P[b][1]).distance_to(Vector2(P[b+1][0],P[b+1][1]))
				if lg>=60.0:schneiden.append([a0,a-1]);m_weg+=lg
				a0=-1
		if schneiden.is_empty():neu.append(r);continue
		n_schnitt+=1
		var start=0
		for sc in schneiden+[[P.size(),P.size()]]:
			# das Reststück behält 1 Punkt in den Doppelabschnitt hinein, damit es die andere Straße erreicht
			var bis=min(sc[0],P.size()-1)
			if sc[0]<P.size():bis=min(sc[0],P.size()-1)
			var stueck=P.slice(start,bis+1)
			var lg2=0.0
			for b in stueck.size()-1:lg2+=Vector2(stueck[b][0],stueck[b][1]).distance_to(Vector2(stueck[b+1][0],stueck[b+1][1]))
			if stueck.size()>=2 and lg2>=25.0:
				var kopie=r.duplicate();kopie.P=stueck;neu.append(kopie)
			start=max(sc[1],0)
	print("NORD_DOPPELT Straßen mit Doppelabschnitt ",n_schnitt,", herausgeschnitten ",int(m_weg)," m")
	return neu
# ---------------- Straßennetz: Enden, Belag, Höhen an Knoten ----------------# ---------------- Straßennetz: Enden, Belag, Höhen an Knoten ----------------
func _rang(ri:int)->int:   # Vorfahrt beim Höhenangleich: kleinere Zahl = bestimmt die Höhe
	var r=ROADS[ri]
	if r.orig=="autobahn":return 0
	if r.orig=="rampe":return 1
	if r.get("belag","asphalt")=="asphalt" and not r.stadt:return 2
	if r.stadt:return 3
	return 4 if r.get("belag","")=="schotter" else 5
func _vor(rj:int,ri:int)->bool:return _rang(rj)<_rang(ri) or (_rang(rj)==_rang(ri) and rj<ri)
# Fahrbahn-Vierecke vorrangiger Straßen, die das Viereck q berühren
func _fremde_quads(q:PackedVector2Array,ri:int)->Array:
	var bb=Rect2(q[0],Vector2.ZERO)
	for v in q:bb=bb.expand(v)
	var out=[];var gesehen={}
	for x in range(int(floor(bb.position.x/20.0))-1,int(floor(bb.end.x/20.0))+2):
		for z in range(int(floor(bb.position.y/20.0))-1,int(floor(bb.end.y/20.0))+2):
			for sg in SEG.get(Vector2i(x,z),[]):
				if sg.x==ri or not _vor(sg.x,ri) or gesehen.has(sg):continue
				gesehen[sg]=true
				var r=ROADS[sg.x];var P:PackedVector2Array=r.P;var n=P.size();var j=sg.y
				if j+1>=n:continue
				var d=(P[j+1]-P[j]).normalized();var nn=Vector2(-d.y,d.x)
				var a=P[j]-(d*r.w*0.6 if j==0 else Vector2.ZERO);var b=P[j+1]+(d*r.w*0.6 if j+1==n-1 else Vector2.ZERO)
				var f=PackedVector2Array([a+nn*r.w,b+nn*r.w,b-nn*r.w,a-nn*r.w])
				if Geometry2D.is_polygon_clockwise(f):f.reverse()
				var fb=Rect2(f[0],Vector2.ZERO)
				for v in f:fb=fb.expand(v)
				if fb.intersects(bb) and not Geometry2D.intersect_polygons(q,f).is_empty():out.append(f)
	return out
func _y_fremd(p:Vector2,ri:int,rand:float)->float:
	# niedrigste Fahrbahnhöhe einer vorrangigen Straße, die den Punkt überdeckt (INF = keine)
	var k=Vector2i(int(floor(p.x/20.0)),int(floor(p.y/20.0)));var y=INF
	for i in [-1,0,1]:
		for j in [-1,0,1]:
			for sg in SEG.get(k+Vector2i(i,j),[]):
				if sg.x==ri or not _vor(sg.x,ri):continue
				var r=ROADS[sg.x]
				if not r.has("Y") or sg.y+1>=r.P.size():continue
				var a:Vector2=r.P[sg.y];var b:Vector2=r.P[sg.y+1]
				var t=clamp((p-a).dot(b-a)/max((b-a).length_squared(),0.0001),0.0,1.0)
				if p.distance_to(a.lerp(b,t))<r.w+rand:y=min(y,lerp(r.Y[sg.y],r.Y[sg.y+1],t))
	return y
# Höhe eines Fahrbahnpunkts, der auf/an einer vorrangigen Straße liegt: genau deren Belag (keine Stufe an der
# Einmündung); liegt die eigene Fahrbahn deutlich tiefer (Unterführung), bleibt sie unberührt
const AN_AUSLAUF=12.0   # m hinter dem Rand der vorrangigen Straße, auf denen die Höhe ausläuft
func _y_an(v:Vector3,ri:int)->float:
	# auf der vorrangigen Fahrbahn (+0,3 m): genau deren Belag; danach über AN_AUSLAUF m linear zur eigenen Höhe
	# (früher harte Kante -> 30–45 % steile Dreiecke direkt neben der Einmündung = "Stufe")
	var p=Vector2(v.x,v.z);var k=Vector2i(int(floor(p.x/20.0)),int(floor(p.y/20.0)))
	var yf=INF;var ueber=1e9
	for i in [-1,0,1]:
		for j in [-1,0,1]:
			for sg in SEG.get(k+Vector2i(i,j),[]):
				if sg.x==ri or not _vor(sg.x,ri):continue
				var r=ROADS[sg.x]
				if not r.has("Y") or sg.y+1>=r.P.size():continue
				var a:Vector2=r.P[sg.y];var b:Vector2=r.P[sg.y+1]
				var t=clamp((p-a).dot(b-a)/max((b-a).length_squared(),0.0001),0.0,1.0)
				var dd=p.distance_to(a.lerp(b,t))-r.w-0.3
				if dd<AN_AUSLAUF:
					var yy=lerp(r.Y[sg.y],r.Y[sg.y+1],t)
					if dd<ueber-0.01 or (abs(dd-ueber)<=0.01 and yy<yf):ueber=dd;yf=yy
	if yf==INF:return v.y
	if v.y<yf+0.06-0.5:return v.y   # deutlich tiefer (Unterführung): unberührt
	if ueber<=0.0:return yf+0.06
	return lerp(yf+0.06,v.y,smoothstep(0.0,AN_AUSLAUF,ueber))
var SCHUERZE_MAT:Material=null
var FB_GELEGT:={}
var GU:={};var su=null;var _unter_mat=null   # Unterlage unter den Gehwegen
var BODEN_TRI:=[]   # Bake: alle gelegten Belagdreiecke (lokal)
# Unterlage je Knoten: Kreisfläche (Radius wie der Gehweg-Schnitt) 4 cm unter dem Belag der nächsten Straße.
# Bleibt zwischen Fahrbahnen, Gehwegen und Ecken an einer Einmündung ein Keil frei, sieht man diese Fläche
# statt des tieferen Geländes; überall sonst liegt sie unsichtbar unter den Belägen. Nicht in Grundstücken.
func _knoten_unterlage():
	var su=L._st(L.M.asphalt,true);var GR=[];var n=0
	for pl in PLATZ:
		var kk=K.KITS.get(pl[0],null)
		if kk!=null and kk.w>=6.0:GR.append([pl[1].affine_inverse(),kk.w*0.5,kk.d,Vector2(pl[1].origin.x,pl[1].origin.z),Vector2(kk.w*0.5,kk.d).length()])
	var hy=func(q:Vector2)->float:
		# Belaghöhe der nächsten Straße (Mittellinie, interpoliert), an Einmündungen wie dort angeglichen
		var kz=Vector2i(int(floor(q.x/20.0)),int(floor(q.y/20.0)));var best=1e9;var yb=-INF;var rb=-1
		for i in [-1,0,1]:
			for jj in [-1,0,1]:
				for sg in SEG.get(kz+Vector2i(i,jj),[]):
					var r=ROADS[sg.x]
					if not r.has("Y") or sg.y+1>=r.P.size():continue
					var a2:Vector2=r.P[sg.y];var b2:Vector2=r.P[sg.y+1]
					var t=clamp((q-a2).dot(b2-a2)/max((b2-a2).length_squared(),0.0001),0.0,1.0)
					var d=q.distance_to(a2.lerp(b2,t))
					if d<best:best=d;yb=lerp(r.Y[sg.y],r.Y[sg.y+1],t);rb=sg.x
		if rb<0:return -INF
		# nur unter Belag/Gehweg (nicht frei über Gelände in den Ecken zwischen den Armen)
		if best>ROADS[rb].w+ROADS[rb].get("sw",0.0)+0.6:return -INF
		return _y_an(Vector3(q.x,yb+0.06,q.y),rb)-0.04
	for ji in JUNC.size():
		var j=JUNC[ji];var c:Vector2=j.p;var R=float(j.r)+3.0;var N=24
		var ring=[[c]]
		for rr in [R*0.5,R]:
			var pk=[]
			for k in N:pk.append(c+Vector2(cos(TAU*k/N),sin(TAU*k/N))*rr)
			ring.append(pk)
		var H={}
		for rg in ring:
			for q in rg:H[q]=hy.call(q)
		var tris=[]
		for k in N:
			tris.append([c,ring[1][k],ring[1][(k+1)%N]])
			tris.append([ring[1][k],ring[2][k],ring[2][(k+1)%N]]);tris.append([ring[1][k],ring[2][(k+1)%N],ring[1][(k+1)%N]])
		for t in tris:
			if H[t[0]]==-INF or H[t[1]]==-INF or H[t[2]]==-INF:continue
			var m=(t[0]+t[1]+t[2])/3.0
			if _im_grund(m,GR):continue
			L._tri(su,Vector3(t[0].x,H[t[0]],t[0].y),Vector3(t[1].x,H[t[1]],t[1].y),Vector3(t[2].x,H[t[2]],t[2].y),Vector3.UP);n+=1
	print("NORD Knoten-Unterlage Dreiecke ",n)
func _im_grund(p:Vector2,GR:Array)->bool:
	for g in GR:
		if p.distance_to(g[3])>g[4]:continue
		var l=g[0]*Vector3(p.x,0,p.y)
		if abs(l.x)<=g[1] and l.z<=0.0 and l.z>=-g[2]:return true
	return false
func _ende_frei(ri:int,p:Vector2)->bool:
	var n=naechst(p,ri)
	return n[2]<0 or n[3]>ROADS[n[2]].w+3.0
func _enden_verbinden():
	# lose Straßenenden mit der nächsten Straße verbinden (Schotterweg), wenn sie nah genug ist
	var n0=ROADS.size();var neu=0
	for ri in n0:
		var r=ROADS[ri]
		if r.orig=="autobahn" or r.P.size()<2:continue
		for ende in [0,r.P.size()-1]:
			var p:Vector2=r.P[ende]
			if not _ende_frei(ri,p):continue
			var n=naechst(p,ri)
			if n[2]<0 or n[2]>=n0 or n[3]>70.0 or n[3]<4.0:continue
			if ROADS[n[2]].orig=="autobahn":continue
			var ziel:Vector2=n[0];var L2=p.distance_to(ziel);var ok=true;var Q=PackedVector2Array()
			var k=0
			while k<=int(ceil(L2/4.0)):
				var q=p.lerp(ziel,min(1.0,k*4.0/L2))
				if _ausgenommen(q+C):ok=false;break
				Q.append(q);k+=1
			if not ok or Q.size()<2:continue
			_neu_n(Q,"piste",false);ROADS[ROADS.size()-1]["belag"]="schotter";neu+=1
	print("NORD Verbinder ",neu)
func _belag_bestimmen():
	var n_s=0;var n_sand=0
	for ri in ROADS.size():
		var r=ROADS[ri]
		if r.has("belag"):n_s+=1;continue
		r["belag"]="asphalt"
		if r.stadt or r.orig in ["autobahn","rampe"]:continue
		var mitte:Vector2=r.P[r.P.size()/2]+C;var b=_boden_art(mitte)
		if r.orig=="piste":
			r["belag"]="sand" if b[2]+b[4]>0.5 else "schotter"
		elif r.S[-1]<500.0 and (_ende_frei(ri,r.P[0]) or _ende_frei(ri,r.P[r.P.size()-1])):
			r["belag"]="sand" if b[2]+b[4]>0.6 else "schotter"   # kurze Stichstraßen: Feld-/Sandweg
		if r.belag=="schotter":n_s+=1
		elif r.belag=="sand":n_sand+=1
	print("NORD Belag Schotter ",n_s," Sand ",n_sand)
# Diagnose: Straßen, die über längere Strecken auf/neben einer anderen liegen (doppelte Linien in den Kartendaten)
func _ueberlappungen_melden():
	var paare={}
	for ri in ROADS.size():
		var r=ROADS[ri]
		for i in r.P.size():
			var k=Vector2i(int(floor(r.P[i].x/20.0)),int(floor(r.P[i].y/20.0)))
			for s in SEG.get(k,[]):
				if s.x<=ri:continue
				var o=ROADS[s.x];var a:Vector2=o.P[s.y];var b:Vector2=o.P[s.y+1]
				var tt=clamp((r.P[i]-a).dot(b-a)/max((b-a).length_squared(),0.0001),0.0,1.0)
				if r.P[i].distance_to(a.lerp(b,tt))<float(r.w)+float(o.w):
					var key=Vector2i(ri,s.x)
					if not paare.has(key):paare[key]=[0,r.P[i]+C]
					paare[key][0]+=1
	var liste=[]
	for k in paare:
		if paare[k][0]>=8:liste.append([paare[k][0],k,paare[k][1]])
	liste.sort_custom(func(x,y):return x[0]>y[0])
	print("NORD_UEBERLAPP Paare ",liste.size())
	for e in liste.slice(0,25):print("NORD_UEBERLAPP ",e[0]," Punkte ",ROADS[e[1].x].get("n","?"),"/",ROADS[e[1].x].get("orig","?")," & ",ROADS[e[1].y].get("n","?"),"/",ROADS[e[1].y].get("orig","?")," bei ",e[2].snapped(Vector2.ONE))
func _knoten_angleichen():
	# Wo eine Straße auf eine vorrangige trifft/sie kreuzt: genau deren Höhe übernehmen, 15 m sanft auslaufen
	var n=0
	# vorrangige zuerst: sonst gleicht sich eine Nebenstraße an eine Höhe an, die danach noch verschoben wird
	var folge=range(ROADS.size());folge.sort_custom(func(a,b):return _vor(a,b))
	for ri in folge:
		var r=ROADS[ri]
		if not r.has("Y"):continue
		var Y:PackedFloat32Array=r.Y;var fest=[]
		for i in r.P.size():
			var yf=_y_fremd(r.P[i],ri,0.5)
			# nur echte Einmündungen/Kreuzungen auf gleicher Höhe angleichen: liegt die andere Straße mehr als 2 m
			# höher/tiefer, ist es eine Über-/Unterführung – vorher wurde die Straße dort 30–50 m auf deren Höhe
			# gezogen (Bergstraße ging senkrecht die Wand hoch)
			if yf<INF and absf(yf-r.Y[i])<=2.0:fest.append([i,yf])
		if fest.is_empty():continue
		var Y2=Y.duplicate()
		for i in r.P.size():
			var g=0.0;var yz=0.0;var bd=1e9
			for f in fest:
				var d=abs(r.S[i]-r.S[f[0]])
				if d<bd:bd=d;yz=f[1]
			if bd<15.0:Y2[i]=lerp(yz,Y[i],smoothstep(0.0,15.0,bd))
		r.Y=Y2;n+=1
	print("NORD Knoten angeglichen ",n)
func _stuecke_frei(P:PackedVector2Array)->Array:   # nur Ausschlüsse/Wasser, keine Maske
	var aus=[];var cur=PackedVector2Array()
	for p in P:
		var drin=not _ausgenommen(p+C)
		if drin:cur.append(p)
		else:
			if cur.size()>=3:aus.append(cur)
			cur=PackedVector2Array()
	if cur.size()>=3:aus.append(cur)
	return aus
# Landstraßen: Stützpunkte alle ~18 m, dann Ecken rund schleifen (Chaikin) -> weiche Kurven und Serpentinen
func _rund(P:PackedVector2Array)->PackedVector2Array:
	var R=PackedVector2Array();R.append(P[0]);var acc=0.0
	for i in range(1,P.size()-1):
		acc+=P[i].distance_to(P[i-1])
		if acc>=18.0:R.append(P[i]);acc=0.0
	if R.size()>1 and R[R.size()-1].distance_to(P[P.size()-1])<7.0:R.remove_at(R.size()-1)
	R.append(P[P.size()-1])
	for it in 3:
		if R.size()<3:break
		var N=PackedVector2Array();N.append(R[0])
		for i in R.size()-1:
			var a=R[i];var b=R[i+1]
			if i>0:N.append(a.lerp(b,0.25))
			if i<R.size()-2:N.append(a.lerp(b,0.75))
		N.append(R[R.size()-1]);R=N
	return _duenn(R)
func _neu_n(P:PackedVector2Array,typ:String,stadt:bool):
	if not stadt and typ in ["land","piste","rampe","autobahn"] and P.size()>2:P=_rund(P)
	var Q=_duenn(P)
	if Q.size()<2:return
	var S=[0.0]
	for i in range(1,Q.size()):S.append(S[-1]+Q[i].distance_to(Q[i-1]))
	if S[-1]<(16.0 if stadt else 30.0):return
	if stadt:
		var dop=0
		for i in range(0,Q.size(),3):
			if auf_fahrbahn(Q[i],-1,1.0):dop+=1
		if dop>=int(ceil(Q.size()/3.0))*0.7:return
	var w=5.0;var sw=2.5
	match typ:
		"gasse":w=3.4;sw=1.2
		"allee":w=7.0;sw=3.5
		"land":w=4.2;sw=0.0
		"autobahn":w=9.0;sw=0.0
		"rampe":w=4.6;sw=0.0
		"piste":w=3.6;sw=0.0
	var ri=ROADS.size()
	var nm={"strasse":"Straße","allee":"Allee","gasse":"Gasse","land":"Landstraße","autobahn":"Autobahn","rampe":"Auffahrt","piste":"Schotterpiste"}[typ]
	var r={"n":"%s %d"%[nm,ri],"P":Q,"w":w,"sw":sw,"typ":("strasse" if typ in ["land","rampe","piste"] else typ),"orig":typ,"S":S,"stadt":stadt}
	r["Y"]=_profil(Q,S,typ,stadt)
	ROADS.append(r)
	for i in Q.size()-1:_seg_ein(ri,i,Q[i],Q[i+1])
func _profil(Q:PackedVector2Array,S:Array,typ:String,stadt:bool)->PackedFloat32Array:
	var n=Q.size();var Y=PackedFloat32Array();Y.resize(n)
	var roh=PackedFloat32Array();roh.resize(n)
	for i in n:roh[i]=hy(Q[i])
	if stadt:return roh
	# Längsprofil: gleitender Mittelwert, dann Steigung begrenzen
	# Landstraßen folgen dem Gelände enger (kürzeres Glättungsfenster, etwas mehr Steigung): vorher schnitten sie am
	# Berg bis 20 m tiefe Schluchten mit senkrechten Wänden ins Gelände bzw. lagen auf hohen Dämmen
	var fen={"autobahn":110.0,"rampe":40.0,"land":28.0,"piste":20.0}.get(typ,28.0)
	var a=0;var b=0;var summe=0.0
	for i in n:
		while b<n and S[b]<=S[i]+fen:summe+=roh[b];b+=1
		while S[a]<S[i]-fen:summe-=roh[a];a+=1
		Y[i]=summe/max(b-a,1)
	var gmax={"autobahn":0.07,"rampe":0.09,"land":0.15,"piste":0.18}.get(typ,0.15)
	for durch in 2:
		for i in range(1,n):Y[i]=clamp(Y[i],Y[i-1]-gmax*(S[i]-S[i-1]),Y[i-1]+gmax*(S[i]-S[i-1]))
		for i in range(n-2,-1,-1):Y[i]=clamp(Y[i],Y[i+1]-gmax*(S[i+1]-S[i]),Y[i+1]+gmax*(S[i+1]-S[i]))
	# über Wasser: mindestens 2 m über dem Meer
	for i in n:Y[i]=max(Y[i],2.0-H0)
	return Y
func y_bei(r,s:float)->float:
	var S:Array=r.S;var i=0
	while i<S.size()-2 and S[i+1]<s:i+=1
	var t=clamp((s-S[i])/max(S[i+1]-S[i],0.001),0.0,1.0)
	return lerp(r.Y[i],r.Y[i+1],t)

func zwischenstrassen():
	# nur im dichten Stadtgebiet und mit Höhe
	var alt=ROADS.size()
	var nur=[]
	for ri in ROADS.size():
		if ROADS[ri].stadt:nur.append(ri)
	var sic=ROADS
	super.zwischenstrassen()
	for ri in range(alt,ROADS.size()):
		var r=ROADS[ri];r["stadt"]=true;r["orig"]="strasse";r["Y"]=_profil(r.P,r.S,"strasse",true)
	_knoten_angleichen()   # neue Zwischenstraßen an die Knotenhöhen anpassen (sonst Rampen/Stufen an Einmündungen)

# ---------------- Stil ----------------
func stil(pl:Vector2)->String:
	var w=pl+C
	for k in ORTE:
		if w.distance_to(ORTE[k][0])<ORTE[k][1]:return k
	var i=_ix(w.x);var kk=_kz(w.y)
	if i<0 or kk<0 or i>=GNX or kk>=GNZ:return "dorf"
	if hs_welt(w.x,w.y)-H0>75.0 and STADT[kk*GNX+i]==1:return "villa"
	match KLASSE[kk*GNX+i]:
		2:return "hoch"
		3:return "ghetto"
		1:return "wohn" if w.y>-3200 else "dorf"
	return "dorf"

func _typ(st:String,ecke:bool,r)->String:
	if not r.get("stadt",true):return "nichts"
	var x=rng.randf();var haupt=r.typ=="allee" or r.S[-1]>350.0
	match st:
		"hoch":
			if ecke and x<0.5:return "laden"
			if x<0.45:return "hochhaus"
			if x<0.8:return "buero"
			if x<0.92:return "laden"
			return "platz"
		"wohn":
			if ecke and x<0.5:return "laden"
			if haupt and x<0.4:return "block"
			if x<0.45:return "reihe"
			if x<0.62:return "block"
			if x<0.8:return "einfam_lang"
			if x<0.86:return "tanke" if haupt else "laden"
			return "einfam_kurz"
		"villa":return "villa" if x<0.85 else "busch"
		"redneck":
			if x<0.55:return "trailer"
			if x<0.7:return "brache"
			if x<0.78:return "bar"
			if x<0.84:return "tanke"
			return "trailer"
		"farm":
			if x<0.35:return "feld"
			if x<0.55:return "scheune"
			if x<0.75:return "einfam_lang"
			return "feld"
		"dorf":
			if x<0.45:return "einfam_lang"
			if x<0.6:return "einfam_kurz"
			if x<0.72:return "reihe"
			if x<0.8:return "laden"
			if x<0.84:return "tanke"
			return "busch"
		"knast","militaer","wflug":return "nichts"
	return super._typ(st,ecke,r)
func _kette(st:String,typ:String)->Array:
	if typ=="nichts":return []
	var rest={"hoch":["buero","laden","busch"],"wohn":["reihe","einfam_kurz","laden","busch"],"villa":["busch"],"redneck":["trailer","brache","busch"],
		"farm":["einfam_kurz","busch"],"dorf":["einfam_kurz","busch"]}
	if not rest.has(st):return super._kette(st,typ)
	var k=[typ]
	for r in rest[st]:
		if r!=typ:k.append(r)
	return k
func _wahl(st:String,typ:String)->String:
	for key in [st+"/"+typ,"nord/"+typ,"sued/"+typ,"ghetto/"+typ]:
		if KITLISTE.has(key):var l=KITLISTE[key];return l[rng.randi()%l.size()]
	return KITLISTE["ghetto/busch"][0]

# ---------------- Aufstellen mit Höhe und Terrasse ----------------
var LOT:=PackedByteArray()   # 1 = Rasterpunkt liegt auf einem Grundstück (gelaende_ziel)
func strasse_y(p:Vector2)->Array:   # [Abstand zur Mittellinie, Fahrbahnhöhe lokal, road] der nächsten Straße
	var best=1e9;var res=[1e9,0.0,-1];var k=Vector2i(int(floor(p.x/20.0)),int(floor(p.y/20.0)))
	for rad in [0,1,2]:
		for i in range(-rad,rad+1):
			for j in range(-rad,rad+1):
				if max(abs(i),abs(j))!=rad:continue
				for sg in SEG.get(k+Vector2i(i,j),[]):
					var r=ROADS[sg.x];var a:Vector2=r.P[sg.y];var b:Vector2=r.P[sg.y+1]
					var t=clamp((p-a).dot(b-a)/max((b-a).length_squared(),0.0001),0.0,1.0);var f=a.lerp(b,t)
					if p.distance_to(f)<best:best=p.distance_to(f);res=[best,lerp(r.Y[sg.y],r.Y[sg.y+1],t),sg.x]
		if res[2]>=0 and rad>=1:break
	return res
# Grundstück darf in keinen Gehwegstreifen (Fahrbahn + Gehweg) einer anderen oder derselben Straße ragen.
# Die Süd-Prüfung tastet die Vorderkante (z<0,5) und die Ecken nicht ab -> Bausatzplatten lagen auf dem
# Gehweg (doppelte Fläche) bzw. der Grundstücksumriss schnitt den Gehweg weg (fehlendes Gehwegstück)
func _rechteck_ok(F:Vector2,t:Vector2,n:Vector2,w:float,d:float)->bool:
	if not super._rechteck_ok(F,t,n,w,d):return false
	var xs=[];var x0=-w*0.5
	while x0<w*0.5:xs.append(x0);x0+=1.5
	xs.append(w*0.5)
	for x in xs:
		var z=0.0
		while z<=d+0.01:
			if _im_gehwegband(F+t*x+n*z):FAIL.rect+=1;return false
			# auch dichter (1,5 m) und bis zur Hinterkante gegen schon belegte Grundstücke (Süd-Prüfung: 2-m-Schritte, Hinterkante
			# bis 2 m ungeprüft -> Einfamilienhaus
			# ragte in einen Laden, Wand_schwebt/Haus_offen im Ladeninneren)
			if _belegt(F+t*clampf(x,-w*0.5+0.7,w*0.5-0.7)+n*clampf(z,0.3,d-0.3)):FAIL.occ+=1;return false
			z+=1.5
		if _im_gehwegband(F+t*x+n*d):FAIL.rect+=1;return false
	# Höhe wie in _setzen (Vorderkante bündig zur Straße). Liegt an Seiten/Rückseite eine andere Straße deutlich
	# höher/tiefer, gäbe es dort eine Stützmauer bzw. Rasenwand neben der Straße – dann lieber kein Haus.
	var sy=strasse_y(F);var h=hy(F)*0.6+hy(F+n*d*0.5)*0.4
	if sy[2]>=0 and sy[0]<ROADS[sy[2]].w+ROADS[sy[2]].sw+(14.0 if d>=28.0 else 8.0):h=sy[1]+0.1
	var umriss=[]
	var xx=-w*0.5
	while xx<=w*0.5+0.01:umriss.append(F+t*xx+n*d);xx+=3.0
	var zz=0.0
	while zz<=d+0.01:umriss.append(F-t*w*0.5+n*zz);umriss.append(F+t*w*0.5+n*zz);zz+=3.0
	for q in umriss:
		var s2=strasse_y(q)
		if s2[2]>=0 and s2[0]<ROADS[s2[2]].w+ROADS[s2[2]].sw+4.0 and absf(s2[1]+0.1-h)>1.2:FAIL.rect+=1;return false
	return true
func _im_gehwegband(p:Vector2)->bool:
	var k=Vector2i(int(floor(p.x/20.0)),int(floor(p.y/20.0)))
	for i in range(-1,2):
		for j in range(-1,2):
			for sg in SEG.get(k+Vector2i(i,j),[]):
				var r=ROADS[sg.x];var a:Vector2=r.P[sg.y];var b:Vector2=r.P[sg.y+1]
				var tt=clamp((p-a).dot(b-a)/max((b-a).length_squared(),0.0001),0.0,1.0)
				var rand=r.w+(float(r.sw) if r.stadt else 0.0)-0.05
				if p.distance_to(a.lerp(b,tt))<rand:return true
	return false
func _setzen(kit:String,F:Vector2,t:Vector2,n:Vector2)->Transform3D:
	var k=K.KITS[kit]
	var mitte=F+n*k.d*0.5
	var h=hy(F)*0.6+hy(mitte)*0.4
	# Grundstück an einer Straße: Vorderkante bündig mit der Fahrbahn (sonst schwebt die Einfahrt oder
	# die Straße liegt im Hang) – wie in der Stadt
	var sy=strasse_y(F)
	if sy[2]>=0 and sy[0]<ROADS[sy[2]].w+ROADS[sy[2]].sw+(14.0 if k.d>=28.0 else 8.0):h=sy[1]+0.1
	var aussen=Vector3(-n.x,0,-n.y);var rechts=Vector3.UP.cross(aussen)
	var xf=Transform3D(Basis(rechts,Vector3.UP,aussen),Vector3(F.x,h-0.14,F.y))
	PLATZ.append([kit,xf])
	var sk="nd_sockel_%d_%d"%[int(k.w),int(k.d)]
	if not kit.begins_with("nd_") and K.KITS.has(sk):PLATZ.append([sk,xf])
	for pk in k.park:PARK.append([pk[0],xf*pk[1]])
	var tt=Vector2(-n.y,n.x)
	TERR.append([[F-tt*(k.w*0.5+1),F+tt*(k.w*0.5+1),F+tt*(k.w*0.5+1)+n*(k.d+1),F-tt*(k.w*0.5+1)+n*(k.d+1)],h+H0])
	return xf

# ---------------- Bausätze ----------------
func kits_bauen():
	if not K.KITS.has("gh_holzL_0"):super.kits_bauen()
	GL.ohne_tags=true
	for i in 6:_kit("nord","hochhaus","nd_hoch_%d"%i,26.0,26.0,func():_k_hochhaus(i))
	for i in 5:_kit("nord","buero","nd_buero_%d"%i,22.0,18.0,func():_k_nbuero(i))
	for i in 3:_kit("nord","platz","nd_platz_%d"%i,24.0,24.0,func():_k_platz(i))
	for i in 12:_kit("nord","villa","nd_villa_%d"%i,30.0,32.0,func():_k_villa(i))
	for i in 6:_kit("nord","trailer","nd_trailer_%d"%i,12.0,16.0,func():_k_trailer(i))
	# Einfamilienhäuser im Stil der Vorlagebilder (Holzverschalung, Schindeldach, Läden, Veranda)
	for i in 8:_kit("nord","einfam_lang","nd_einfam_L%d"%i,12.0,24.0,func():_k_einfam(i,true))
	for i in 8:_kit("nord","einfam_kurz","nd_einfam_K%d"%i,12.0,16.0,func():_k_einfam(i,false))
	for i in 2:_kit("nord","bar","nd_bar_%d"%i,16.0,16.0,func():_k_bar(i))
	_kit("nord","tanke","nd_tanke",26.0,22.0,func():_k_tanke())
	for i in 2:_kit("nord","scheune","nd_scheune_%d"%i,24.0,28.0,func():_k_scheune(i))
	for i in 3:_kit("nord","feld","nd_feld_%d"%i,30.0,30.0,func():_k_feld(i))
	_kit("nord","wasserturm","nd_wasserturm",10.0,10.0,func():_k_wasserturm())
	for i in 3:_kit("nord","kaktus","nd_kaktus_%d"%i,4.0,4.0,func():_k_kaktus(i))
	for i in 3:_kit("nord","fels","nd_fels_%d"%i,6.0,6.0,func():_k_fels(i))
	_kit("nord","zellen","nd_zellen",44.0,18.0,func():_k_zellenblock())
	_kit("nord","wachturm","nd_wachturm",5.0,5.0,func():_k_wachturm())
	_kit("nord","kaserne","nd_kaserne",34.0,14.0,func():_k_kaserne())
	_kit("nord","jet","nd_jet",16.0,18.0,func():_k_jet())
	# Knast und Militär dichter: Verwaltung, Sporthof, Torhaus, Hubschrauberplatz, Tanklager, Containerreihe
	_kit("nord","knast_haupt","nd_knast_haupt",64.0,24.0,func():_k_knast_haupt())
	_kit("nord","sporthof","nd_sporthof",34.0,26.0,func():_k_sporthof())
	_kit("nord","torhaus","nd_torhaus",22.0,12.0,func():_k_torhaus())
	_kit("nord","heliplatz","nd_heliplatz",26.0,26.0,func():_k_heliplatz())
	_kit("nord","tanklager","nd_tanklager",30.0,18.0,func():_k_tanklager())
	_kit("nord","container","nd_container_reihe",40.0,8.0,func():_k_containerreihe())
	_kit("nord","panzer","nd_panzer",5.0,8.0,func():_k_panzer())
	_kit("nord","radar","nd_radar",12.0,12.0,func():_k_radar())
	_kit("nord","wrackflieger","nd_wrackflieger",30.0,32.0,func():_k_wrackflieger())
	_kit("nord","huette","nd_huette",8.0,8.0,func():GL.huette(_P(0,0,4.0),5.0,4.0,2.5,0.0,Color(0.55,0.5,0.45));K.LOD.append([Transform3D(Basis(),_P(0,1.2,4.0)),Vector3(5,2.5,4),Color(0.55,0.5,0.45),Color(0,0,0,0)]))
	# Landschaft: Bäume, Gras, Steine, Hochstand, Schrottplatz, Zeltlager, Holzstapel
	for i in 4:_kit("land","laub","ld_laub_%d"%i,5.0,5.0,func():_k_laub(i))
	for i in 3:_kit("land","nadel","ld_nadel_%d"%i,4.0,4.0,func():_k_nadel(i))
	for i in 3:_kit("land","gras","ld_gras_%d"%i,2.0,2.0,func():_k_gras(i))
	for i in 3:_kit("land","stein","ld_stein_%d"%i,3.0,3.0,func():_k_stein(i))
	_kit("land","fern","ld_fern_laub",5.0,5.0,func():_k_fernbaum(false))
	_kit("land","fern","ld_fern_nadel",4.0,4.0,func():_k_fernbaum(true))
	_kit("land","hochstand","ld_hochstand",5.0,5.0,func():_k_hochstand())
	_kit("land","schrott","ld_schrott",40.0,32.0,func():_k_schrott())
	_kit("land","camp","ld_camp",14.0,12.0,func():_k_camp())
	_kit("land","holz","ld_holz",6.0,4.0,func():_k_holzstapel())
	GL.ohne_tags=false
	# Sockel-Bausätze für die aus Süd/Ghetto geliehenen Bausätze (Läden, Reihenhäuser, Holzhäuser …):
	# sie werden im Norden zusätzlich darunter gesetzt (siehe _setzen)
	var groessen={}
	for kn in K.KITS:
		if kn.begins_with("nd_") or kn.begins_with("nt_"):continue
		var kk=K.KITS[kn];groessen["nd_sockel_%d_%d"%[int(kk.w),int(kk.d)]]=[kk.w,kk.d]
	for sn in groessen:
		var g=groessen[sn]
		_kit("nord","sockel",sn,g[0],g[1],func():pass)
	print("NORD Bausätze ",K.KITS.size())

func _k_hochhaus(i:int):
	L.box(L.M.pflaster,_P(0,-0.07,13),Vector3(26,0.16,26),Basis(),0.0)
	var h=[34.0,46.0,58.0,40.0,70.0,52.0][i];var wv=[20.0,18.0,16.0,22.0,15.0,19.0][i]
	var glas=L.M.glas[i%L.M.glas.size()];var c=_P(0,0,13)
	var rahmen=T([Color(0.82,0.82,0.85),Color(0.35,0.37,0.42),Color(0.72,0.66,0.58),Color(0.9,0.9,0.92),Color(0.2,0.22,0.28),Color(0.62,0.35,0.28)][i])
	L.box(rahmen,c+Vector3(0,2.6,0),Vector3(wv+1.0,5.2,wv+1.0),Basis(),0.05)
	L.box(L.M.glas[1],c+Vector3(0,2.0,(wv+1.0)*0.5+0.02),Vector3(wv*0.7,3.4,0.05),Basis(),0.0)
	L.box(glas,c+Vector3(0,5.2+(h-5.2)*0.5,0),Vector3(wv,h-5.2,wv),Basis(),0.05)
	var y=5.2
	while y<h:
		L.box(rahmen,c+Vector3(0,y,0),Vector3(wv+0.25,0.45 if i%2==0 else 0.25,wv+0.25),Basis(),0.0);y+=3.4
	if i%2==1:
		for sx in [-1,1]:
			for k in 4:L.box(rahmen,c+Vector3(sx*wv*0.5*(1-k*0.5)*1.0+(0 if k==0 else 0),(h+5.2)*0.5,wv*0.5+0.1),Vector3(0.4,h-5.2,0.2),Basis(),0.0)
	L.box(rahmen,c+Vector3(0,h+0.8,0),Vector3(wv*0.6,1.6,wv*0.6),Basis(),0.03)
	if i==4:L.zyl(L.M.metall,c+Vector3(0,h+1.6,0),c+Vector3(0,h+12,0),0.25,1.1)
	K.haupt(c+Vector3(0,h*0.5,0),Vector3(wv,h,wv),Basis(),Color(0.4,0.55,0.7) if i%3!=2 else Color(0.72,0.66,0.58),Color(0.3,0.3,0.33))
	GL.label(["BANK","VERSICHERUNG","HOTEL","TOWER","PLAZA","OFFICES"][i],c+Vector3(0,4.4,(wv+1.0)*0.5+0.06),Basis(),0.012,Color(1,1,1),Color(0.1,0.1,0.15),wv*0.8)
func _k_nbuero(i:int):
	_boden(22,18,Color(0.5,0.5,0.48))
	L._haus(_P(0,0,1.0),21.0,14.0,AUSSEN,{"stock":[4,5,6,5,4][i],"laden":i%2==0})
	var H=3.7+([4,5,6,5,4][i]-1)*3.15
	K.haupt(_P(0,H*0.5,8.0),Vector3(21,H,14),Basis(),Color(0.8,0.72,0.62) if i%2 else Color(0.62,0.33,0.25),Color(0.33,0.33,0.33))
func _k_platz(i:int):
	L.box(L.M.pflaster,_P(0,-0.07,12),Vector3(24,0.16,24),Basis(),0.0)
	var c=_P(0,0,12)
	if i==0:
		L.zyl(L.M.stein,c,c+Vector3(0,0.6,0),4.0,1.05);L.zyl(T(Color(0.3,0.6,0.85)),c+Vector3(0,0.55,0),c+Vector3(0,0.62,0),3.6)
		L.zyl(L.M.stein,c,c+Vector3(0,2.4,0),0.5,1.1)
	for k in 4:L._baum(c+Vector3([-8,8,-8,8][k],0,[-8,-8,8,8][k]))
	L._bank(c+Vector3(-4,0,6),Vector3(0,0,-1));L._bank(c+Vector3(4,0,-6),Vector3(0,0,1))
func _k_villa(i:int):
	# drei Bauarten mit Varianten: 0 modern (Flachdach, Beton, Glas, Lamellen), 1 mediterran (Ziegeldach, Turm,
	# Bögen, Läden), 2 Hanghaus (Doppelgarage unten, Wohnhaus darüber, Außentreppe)
	_boden(30,32,[Color(0.42,0.6,0.28),Color(0.45,0.62,0.3),Color(0.4,0.57,0.27)][i%3])
	var art=i%3
	if art==0:_villa_modern(i)
	elif art==1:_villa_mediterran(i)
	else:_villa_hang(i)
	_villa_garten(i)
func _dach_sattel(c:Vector3,B:float,TT:float,DH:float,farbe:Color,wand:Color,first_x:=true):
	# Satteldach (First entlang x) mit Überstand und Giebeldreiecken in Wandfarbe
	var w=atan2(DH,TT*0.5);var lg=sqrt(DH*DH+TT*TT*0.25)+0.8
	for sz in [-1.0,1.0]:
		_mb(farbe,c+Vector3(0,DH*0.5+0.12,sz*(TT*0.25+0.14)),Vector3(B+1.2,0.24,lg),Basis(Vector3.RIGHT,sz*w),0.04)
		# Ziegelreihen (Rillen) für die Optik
		for k in 4:_mb(farbe.darkened(0.18),c+Vector3(0,DH*(0.18+k*0.2)+0.25,sz*TT*0.5*(0.82-k*0.2)),Vector3(B+1.22,0.05,0.08),Basis(Vector3.RIGHT,sz*w),0.0)
	_mb(farbe.darkened(0.25),c+Vector3(0,DH+0.2,0),Vector3(B+1.2,0.22,0.42),Basis(),0.0)
	for sx in [-1.0,1.0]:
		var a=c+Vector3(sx*B*0.5,0,-TT*0.5);var b=c+Vector3(sx*B*0.5,0,TT*0.5);var t=c+Vector3(sx*B*0.5,DH,0)
		var st=L._st(T(wand));L._tri(st,a,b,t,Vector3(sx,0,0))
func _dach_pyramide(c:Vector3,B:float,TT:float,DH:float,farbe:Color):
	var st=L._st(T(farbe))
	var e=[c+Vector3(-B*0.5-0.4,0,-TT*0.5-0.4),c+Vector3(B*0.5+0.4,0,-TT*0.5-0.4),c+Vector3(B*0.5+0.4,0,TT*0.5+0.4),c+Vector3(-B*0.5-0.4,0,TT*0.5+0.4)]
	var top=c+Vector3(0,DH,0)
	for k in 4:
		var a=e[k];var b=e[(k+1)%4];var m=(a+b)*0.5-c;m.y=0
		L._tri(st,a,b,top,(m.normalized()+Vector3(0,0.8,0)).normalized())
func _cypresse(p:Vector3,h:float):
	_mb(Color(0.35,0.26,0.18),p+Vector3(0,0.4,0),Vector3(0.18,0.8,0.18),Basis(),0.0)
	L.kugel(T(Color(0.16,0.34,0.18)),p+Vector3(0,h*0.55,0),Vector3(0.75,h*0.5,0.75),1.06)
func _villa_modern(i:int):
	var weiss=_W([Color(0.96,0.95,0.92),Color(0.86,0.85,0.83),Color(0.92,0.9,0.86),Color(0.78,0.78,0.76)][i%4])
	var beton=Color(0.68,0.67,0.65)
	var c=_P(-2,0,18)
	L.box(weiss,c+Vector3(0,1.8,0),Vector3(16,3.6,11),Basis(),0.05)
	L.box(weiss,c+Vector3(2,5.2,-1),Vector3(12,3.2,9),Basis(),0.05)
	L.box(_W(beton),c+Vector3(-5.5,1.8,0),Vector3(5,3.62,11.02),Basis(),0.0)   # Sichtbeton-Teil
	L.box(T(Color(0.25,0.25,0.28)),c+Vector3(2,6.9,-1),Vector3(13,0.25,10),Basis(),0.03)
	L.box(T(Color(0.25,0.25,0.28)),c+Vector3(0,3.7,0),Vector3(17,0.25,12),Basis(),0.03)
	L.box(L.M.glas[1],c+Vector3(0,1.7,5.53),Vector3(12,2.8,0.05),Basis(),0.0)
	L.box(L.M.glas[1],c+Vector3(2,5.1,3.53),Vector3(10,2.4,0.05),Basis(),0.0)
	# Lamellen vor dem Obergeschoss, Glasgeländer an der Dachterrasse
	var holz=Color(0.55,0.4,0.28)
	for k in 14:_mb(holz,c+Vector3(-3.2+k*0.55,5.1,3.62),Vector3(0.12,2.9,0.12),Basis(),0.0)
	_mb(Color(0.7,0.82,0.88),c+Vector3(-6,4.35,5.9),Vector3(4.0,0.95,0.04),Basis(),0.0)
	# Rahmen der Glasfront
	for x in [-6.0,-2.0,2.0,6.0]:_mb(Color(0.2,0.2,0.22),c+Vector3(x,1.7,5.58),Vector3(0.12,2.8,0.06),Basis(),0.0)
	K.haupt(c+Vector3(0,3.5,0),Vector3(16,7,11),Basis(),Color(0.95,0.94,0.9),Color(0.25,0.25,0.28))
	# Pool, Terrasse, Palmen, Garage
	L.box(L.M.pflaster,_P(-2,0.02,8.5),Vector3(14,0.04,5),Basis(),0.0)
	# Becken: weißer Rand als Rahmen, Wasser 3 cm darunter (nichts liegt doppelt)
	L.box(T(Color(0.2,0.6,0.85)),_P(-4,0.095,8.0),Vector3(8.0,0.03,3.6),Basis(),0.0)
	for e in [[Vector3(0,0,1.95),Vector3(8.6,0.14,0.3)],[Vector3(0,0,-1.95),Vector3(8.6,0.14,0.3)],[Vector3(4.15,0,0),Vector3(0.3,0.14,3.6)],[Vector3(-4.15,0,0),Vector3(0.3,0.14,3.6)]]:
		L.box(L.M.weiss,_P(-4,0.07,8.0)+e[0]*Vector3(1,1,-1),e[1],Basis(),0.0)
	for k in 2:_mb(Color(0.95,0.95,0.95),_P(1.2+k*1.4,0.25,7.2),Vector3(0.7,0.3,1.9),Basis(),0.0)   # Liegen
	palme(_P(7,0,7),8.0+float(i%3));palme(_P(-11,0,10),9.0)
	_cypresse(_P(-12.5,0,4.0),5.5)
	L.box(weiss,_P(10,1.6,22),Vector3(7,3.2,8),Basis(),0.04);L.koll_box(_P(10,1.6,22),Vector3(7,3.2,8))
	L.box(T(Color(0.4,0.4,0.42)),_P(10,1.3,17.98),Vector3(5,2.6,0.08),Basis(),0.0)
func _villa_mediterran(i:int):
	var creme=[Color(0.95,0.88,0.72),Color(0.93,0.84,0.66),Color(0.97,0.92,0.8),Color(0.9,0.8,0.62)][i%4]
	var ziegel=[Color(0.74,0.36,0.22),Color(0.68,0.32,0.2),Color(0.78,0.42,0.26)][i%3]
	var laden=[Color(0.25,0.45,0.32),Color(0.2,0.35,0.55),Color(0.5,0.32,0.2)][i%3]
	var c=_P(-1,0,19)
	var B:=15.0;var TT:=10.0;var H:=6.6
	_mb(Color(0.62,0.58,0.52),c+Vector3(0,0.3,0),Vector3(B+0.3,0.6,TT+0.3))
	L.box(_W(creme),c+Vector3(0,0.6+H*0.5,0),Vector3(B,H,TT),Basis(),0.05)
	K.haupt(c+Vector3(0,0.6+H*0.5,0),Vector3(B,H,TT),Basis(),creme,ziegel,1,true)
	_dach_sattel(c+Vector3(0,0.6+H,0),B,TT,2.4,ziegel,creme)
	# Zierleisten, Dachkante
	_mb(Color(0.98,0.95,0.88),c+Vector3(0,0.6+H-0.15,TT*0.5+0.06),Vector3(B+0.1,0.3,0.12),Basis(),0.0)
	_mb(Color(0.98,0.95,0.88),c+Vector3(0,3.75,TT*0.5+0.05),Vector3(B+0.1,0.18,0.1),Basis(),0.0)
	# Turm mit Pyramidendach an der Ecke
	var tc=c+Vector3(-B*0.5+1.8,0,TT*0.5-1.8)
	_mb(creme,tc+Vector3(0,0.6+5.0,0),Vector3(4.0,10.0,4.0),Basis(),0.05)
	_dach_pyramide(tc+Vector3(0,10.6,0),4.0,4.0,2.6,ziegel)
	_ef_fenster(tc+Vector3(0,8.4,2.0),0.0,laden,0.9,1.3)
	# Bogengang (Loggia) im Erdgeschoss
	for k in 4:
		var x=-2.5+k*3.0
		_mb(Color(0.98,0.95,0.88),c+Vector3(x,1.9,TT*0.5+1.4),Vector3(0.5,2.6,0.5),Basis(),0.0)
	_mb(Color(0.98,0.95,0.88),c+Vector3(2.0,3.4,TT*0.5+1.4),Vector3(9.6,0.5,0.6),Basis(),0.0)
	for k in 3:L.zyl(T(creme),c+Vector3(-1.0+k*3.0,3.15,TT*0.5+1.1),c+Vector3(-1.0+k*3.0,3.15,TT*0.5+1.7),1.25,1.0)
	_mb(Color(0.78,0.5,0.32),c+Vector3(2.0,0.62,TT*0.5+1.4),Vector3(9.6,0.06,2.6),Basis(),0.0)   # Fischgrät-Ziegelboden
	# Fenster mit Läden, Balkon mit Blumenkästen
	for x in [-3.6,0.0,3.6]:_ef_fenster(c+Vector3(x,5.0,TT*0.5),0.0,laden)
	for sx in [-1.0,1.0]:
		for z in [-2.4,2.4]:
			_ef_fenster(c+Vector3(sx*B*0.5,2.4,z),sx*PI*0.5,laden);_ef_fenster(c+Vector3(sx*B*0.5,5.0,z),sx*PI*0.5,laden)
	_mb(Color(0.2,0.2,0.22),c+Vector3(0,4.55,TT*0.5+0.75),Vector3(3.2,0.12,1.5),Basis(),0.0)
	for k in 9:_mb(Color(0.15,0.15,0.17),c+Vector3(-1.5+k*0.375,5.0,TT*0.5+1.48),Vector3(0.05,0.9,0.05),Basis(),0.0)
	_mb(Color(0.15,0.15,0.17),c+Vector3(0,5.45,TT*0.5+1.48),Vector3(3.2,0.06,0.06),Basis(),0.0)
	for k in 3:L.kugel(T([Color(0.9,0.3,0.4),Color(0.95,0.75,0.2),Color(0.8,0.35,0.7)][k]),c+Vector3(-1.0+k*1.0,5.6,TT*0.5+1.45),Vector3(0.3,0.18,0.15),1.0)
	# Schornstein mit kleinem Dach
	_mb(creme,c+Vector3(B*0.3,0.6+H+1.8,-1.5),Vector3(0.9,3.0,0.9))
	_mb(ziegel,c+Vector3(B*0.3,0.6+H+3.4,-1.5),Vector3(1.2,0.18,1.2),Basis(),0.0)
	# Tür mit Vordach
	_mb(Color(0.4,0.25,0.15),c+Vector3(4.6,1.75,TT*0.5+0.06),Vector3(1.4,2.3,0.08),Basis(),0.0)
	# Innenhof-Brunnen und Zypressen
	var br=_P(-4,0,8.5)
	L.zyl(T(Color(0.8,0.75,0.65)),br,br+Vector3(0,0.55,0),1.4,1.0)
	L.zyl(T(Color(0.25,0.55,0.75)),br+Vector3(0,0.46,0),br+Vector3(0,0.52,0),1.2,1.0);L.koll_box(br+Vector3(0,0.26,0),Vector3(2.6,0.52,2.6))   # Wasser unter dem Rand, Brunnen begehbar
	L.zyl(T(Color(0.8,0.75,0.65)),br,br+Vector3(0,1.5,0),0.25,1.0)
	_mb(Color(0.78,0.5,0.32),_P(-2,0.02,8.5),Vector3(13,0.04,5.5),Basis(),0.0)
	for k in 4:_cypresse(_P(-13.0+k*0.0,0,6.0+k*4.0),5.0+float((i+k)%3))
	_cypresse(_P(9.0,0,6.0),5.5)
	L.box(T(creme),_P(10,1.6,23),Vector3(7,3.2,8),Basis(),0.04);L.koll_box(_P(10,1.6,23),Vector3(7,3.2,8))
	_dach_sattel(_P(10,3.2,23),7.0,8.0,1.4,ziegel,creme)
	L.box(T(Color(0.45,0.3,0.2)),_P(10,1.3,18.98),Vector3(5,2.6,0.08),Basis(),0.0)
func _villa_hang(i:int):
	# Doppelgarage auf Straßenhöhe vorne, Wohnhaus darüber, Treppe seitlich zum Eingang, Pflanzkübel, Wandlaternen
	var wand=[Color(0.9,0.86,0.78),Color(0.78,0.82,0.86),Color(0.88,0.8,0.7),Color(0.84,0.84,0.8)][i%4]
	var dach=[Color(0.3,0.3,0.32),Color(0.5,0.3,0.24),Color(0.36,0.33,0.3)][i%3]
	var stein=Color(0.6,0.57,0.52)
	var c=_P(0,0,14)
	# Garagengeschoss (Bruchstein) mit zwei Toren
	L.box(_W(stein,"stein"),c+Vector3(0,1.6,0),Vector3(14,3.2,12),Basis(),0.05)
	for k in 6:_mb(stein.darkened(0.15),c+Vector3(0,0.45+k*0.5,6.01),Vector3(14.02,0.05,0.02),Basis(),0.0)
	for x in [-3.4,3.4]:
		_mb(Color(0.85,0.85,0.82),c+Vector3(x,1.25,6.04),Vector3(5.0,2.5,0.08),Basis(),0.0)
		for k in 5:_mb(Color(0.7,0.7,0.68),c+Vector3(x,0.3+k*0.48,6.09),Vector3(4.9,0.04,0.02),Basis(),0.0)
	L.koll_box(c+Vector3(0,1.6,0),Vector3(14,3.2,12))
	# Wohngeschoss darüber, Satteldach
	L.box(_W(wand),c+Vector3(0,3.2+1.6,-0.5),Vector3(13,3.2,11),Basis(),0.05)
	K.haupt(c+Vector3(0,3.2,0),Vector3(14,6.4,12),Basis(),wand,dach,1,true)
	_dach_sattel(c+Vector3(0,6.4,-0.5),13.0,11.0,2.6,dach,wand)
	for x in [-4.0,0.0,4.0]:_ef_fenster(c+Vector3(x,4.8,5.0),0.0,Color(0.2,0.3,0.25))
	_mb(Color(0.95,0.94,0.9),c+Vector3(0,3.25,6.1),Vector3(14.1,0.18,0.3),Basis(),0.0)   # Gesims über den Toren
	# Außentreppe rechts hoch zum Eingang, Geländer
	for k in 11:
		# jede Stufe als Block bis zum Boden (nichts hängt in der Luft)
		_mb(stein,c+Vector3(8.0,(k+1)*0.15,5.0-k*0.32),Vector3(1.4,(k+1)*0.3,0.34),Basis(),0.0)
		L.koll_box(c+Vector3(8.0,(k+1)*0.15,5.0-k*0.32),Vector3(1.4,(k+1)*0.3,0.34))
	_mb(stein,c+Vector3(8.0,1.65,1.6),Vector3(1.4,3.3,0.6),Basis(),0.0)
	_mb(Color(0.15,0.15,0.17),c+Vector3(8.7,2.2,3.4),Vector3(0.05,0.05,3.8),Basis(Vector3.RIGHT,0.75),0.0)
	_mb(Color(0.4,0.26,0.16),c+Vector3(6.6,4.4,0.6),Vector3(0.08,2.2,1.1),Basis(),0.0)   # Haustür oben
	# Wandlaternen, Hausnummer, Pflanzkübel
	for x in [-6.2,0.0,6.2]:
		_mb(Color(0.12,0.12,0.14),c+Vector3(x,2.4,6.12),Vector3(0.18,0.32,0.14),Basis(),0.0)
		_mb(Color(1.0,0.9,0.6),c+Vector3(x,2.4,6.2),Vector3(0.12,0.2,0.04),Basis(),0.0)
	_mb(Color(0.95,0.95,0.92),c+Vector3(-0.2,2.7,6.1),Vector3(0.5,0.3,0.04),Basis(),0.0)
	for x in [-7.5,7.5]:
		L.zyl(T(Color(0.55,0.35,0.25)),_P(x,0,1.2),_P(x,0.7,1.2),0.45,1.0)
		L.kugel(T(Color(0.3,0.55,0.25)),_P(x,1.0,1.2),Vector3(0.55,0.5,0.55),1.06)
	# Einfahrt vor den Toren
	_mb(Color(0.5,0.49,0.47),_P(0,0.01,4.0),Vector3(13.0,0.04,8.0),Basis(),0.0)
	palme(_P(-11,0,20),8.0)
	_cypresse(_P(11.5,0,24.0),5.0)
func _villa_garten(i:int):
	# Gartenmauern: warmer Putz statt Weiß, Pfeiler alle 4 m, Abdeckplatte oben, Sockelstreifen unten,
	# Pflanzen am Fuß (zur Straße). Mauern reichen in den Sockel hinunter (am Hang keine Luft darunter).
	# Vorn eine Öffnung für die Zufahrt (Garage): modern/mediterran rechts, Hanghaus in der Mitte
	var o0=5.0;var o1=15.0
	if i%3==2:o0=-7.4;o1=9.2
	var putz=T([Color(0.86,0.8,0.7),Color(0.82,0.76,0.66),Color(0.88,0.84,0.76),Color(0.8,0.74,0.64),Color(0.85,0.82,0.74)][i%5])
	var stein=_zweiseitig([Color(0.62,0.6,0.56),Color(0.66,0.55,0.45),Color(0.58,0.56,0.54)][i%3]);var deck=T(Color(0.5,0.48,0.45))   # Gartenmauern zweiseitig (Haus_offen von der Straße)
	for sx in [-1,1]:
		var x=sx*(15-0.15)
		L.box(putz,_P(x,-5.9,16),Vector3(0.3,16.2,32),Basis(),0.02);L.koll_box(_P(x,1.1,16),Vector3(0.3,2.2,32))
		# Seitenmauer beginnt hinter der Frontmauer: Abdeckplatte, Sockelstreifen und Eckpfeiler lagen an der Ecke
		# doppelt und gleich hoch übereinander (doppelte Fläche)
		L.box(deck,_P(x,2.26,16.25),Vector3(0.46,0.12,31.6),Basis(),0.0)
		L.box(stein,_P(x,0.2,16.2),Vector3(0.34,0.4,31.62),Basis(),0.0)
		for k in range(1,9):L.box(stein,_P(x,1.1,0.3+k*3.9),Vector3(0.5,2.3,0.5),Basis(),0.0)
	var laub=T(Color(0.32,0.55,0.25));var bluete=T(Color(0.85,0.45,0.6));var fuge=T(Color(0.46,0.44,0.41))
	for seg in [[-15.0,o0],[o1,15.0]]:
		var x0:float=seg[0];var x1:float=seg[1];var lg=x1-x0
		if lg<0.6:continue
		var xm=(x0+x1)*0.5
		L.box(putz,_P(xm,-5.9,0.2),Vector3(lg,16.2,0.3),Basis(),0.02);L.koll_box(_P(xm,1.1,0.2),Vector3(lg,2.2,0.3))
		L.box(deck,_P(xm,2.26,0.2),Vector3(lg+0.1,0.12,0.46),Basis(),0.0)
		L.box(stein,_P(xm,0.2,0.2),Vector3(lg+0.02,0.4,0.34),Basis(),0.0)
		var k=0.0
		while x0+0.2+k<=x1-0.2:
			L.box(stein,_P(x0+0.2+k,1.1,0.2),Vector3(0.5,2.3,0.5),Basis(),0.0)
			k+=4.0
		L.box(stein,_P(x1-0.2,1.1,0.2),Vector3(0.5,2.3,0.5),Basis(),0.0)
		# Pflanzbeet vor der Mauer: Steintrog bis 1,5 m unter Grundstückshöhe, gestutzte Hecke als Band
		# Trog 20 cm über Gehweghöhe: steht auf dem Gehweg statt gleichauf mit ihm (sonst doppelte Fläche)
		L.box(stein,_P(xm,-0.65,-0.45),Vector3(lg,2.1,0.62),Basis(),0.02);L.koll_box(_P(xm,-0.65,-0.45),Vector3(lg,2.1,0.62))
		L.box(deck,_P(xm,0.42,-0.45),Vector3(lg+0.04,0.06,0.66),Basis(),0.0)
		var n=int(floor(lg))
		for q in n+1:L.box(fuge,_P(x0+q*lg/max(n,1),-0.75,-0.77),Vector3(0.05,1.9,0.02),Basis(),0.0)
		for q in 3:L.box(fuge,_P(xm,-1.4+q*0.55,-0.77),Vector3(lg,0.04,0.02),Basis(),0.0)
		var nh=max(1,int(round(lg/2.0)));var bw=lg/nh
		for q in nh:
			var hh=0.55+0.12*sin(float(q)*1.7+float(i)+x0)
			L.box(laub,_P(x0+bw*(q+0.5),0.45+hh*0.5,-0.45),Vector3(bw+0.02,hh,0.5),Basis(),0.03)
			if q%3==0:L.kugel(bluete,_P(x0+bw*(q+0.5),0.5+hh,-0.45),Vector3(0.22,0.14,0.22),1.0)
	# Tor in der Öffnung (Hanghaus: offen, Einfahrt direkt vor den Garagen)
	if i%3!=2:L.box(T(Color(0.15,0.15,0.17)),_P((o0+o1)*0.5,1.0,0.2),Vector3(o1-o0-2.0,2.0,0.1),Basis(),0.0)
	var auto=["c_luxus","c_sport","c_suv","c_jdm","c_luxus"][i%5]
	if i%3==2:L._park(Transform3D(Basis(Vector3.UP,PI),_P(-3.4,0.0,4.2)),auto)
	else:L._park(Transform3D(Basis(Vector3.UP,PI),_P(10,0.0,12)),auto)
# Grundstücke im Norden liegen am Hang: unter der Rasenplatte ein 4 m tiefer Sockel (Erde/Mauer),
# damit nichts in der Luft hängt, wenn das Gelände neben dem Grundstück abfällt
func _boden(w:float,d:float,farbe:Color):
	super._boden(w,d,farbe)
	# oberer Rand in Rasenfarbe: wo der Sockel knapp durchs Gelände stößt, sieht man keine dunkle Naht
	L.box(T(farbe),_P(0,-2.1,d*0.5),Vector3(w-0.02,4.0,d-0.02),Basis(),0.0)
	# flache Rasen-Schräge an Seiten und Rückseite: keine 6-cm-Stufe zum Gelände -> keine gestrichelte Konturlinie
	# Schräge bis zur Unterkante des 4-m-Rasenkörpers: am Hang (tiefer liegende Straße) hob die flache Schräge vom
	# Gelände ab und man sah von unten ihre Rückseite (Haus_offen am Rasen von Einfamilienhaus/Scheune)
	var so=L._st(_zweiseitig(farbe),true);var b:=1.2;var o:=0.025;var u:=-4.0
	var A=_P(-w*0.5,o,0);var B=_P(-w*0.5,o,d);var C2=_P(w*0.5,o,d);var D=_P(w*0.5,o,0)
	var A2=_P(-w*0.5-b,u,0);var B2=_P(-w*0.5-b,u,d+b);var C3=_P(w*0.5+b,u,d+b);var D2=_P(w*0.5+b,u,0)
	for q in [[A,A2,B2,B],[B,B2,C3,C2],[C2,C3,D2,D]]:
		L._tri(so,q[0],q[1],q[2],Vector3.UP);L._tri(so,q[0],q[2],q[3],Vector3.UP)
# JEDER Bausatz im Norden (Villa, Laden, Reihenhaus, Trailer …) bekommt den Sockel unter seine ganze Fläche –
# nicht nur die mit Rasenplatte. Sonst hängen Mauern/Häuser über tiefer liegenden Nachbargrundstücken.
func _kit(stil_:String,typ:String,name:String,w:float,d:float,f:Callable):
	var mit=func():
		f.call()
		if not (name.begins_with("nt_") or name.contains("kaktus") or name.contains("fels") or name.contains("jet")):
			# Sockel als Bruchstein-/Ziegelmauer (keine glatte Platte), oben eine Abdeckkante
			L.box(L.M.ziegel[3],_P(0,-5.25,d*0.5),Vector3(w-0.04,10.0,d-0.04),Basis(),0.0)
			L.box(T(Color(0.52,0.5,0.47)),_P(0,-0.3,d*0.5),Vector3(w+0.02,0.14,d+0.02),Basis(),0.0)
			# Sockel mit Kollision (Oberkante knapp unter dem Grundstücksboden): man läuft nicht durch ihn hindurch
			L.koll_box(_P(0,-5.02,d*0.5),Vector3(w-0.04,10.0,d-0.04))
	super._kit(stil_,typ,name,w,d,mit)
const EF_WAND:=[Color(0.72,0.24,0.2),Color(0.86,0.76,0.56),Color(0.45,0.52,0.62),Color(0.6,0.72,0.62),Color(0.9,0.88,0.8),Color(0.55,0.5,0.62),Color(0.82,0.62,0.42),Color(0.5,0.62,0.7)]
const EF_LADEN:=[Color(0.2,0.3,0.25),Color(0.35,0.25,0.18),Color(0.62,0.2,0.18),Color(0.9,0.9,0.86),Color(0.2,0.28,0.45),Color(0.95,0.93,0.88),Color(0.25,0.35,0.3),Color(0.6,0.18,0.15)]
func _mb(c:Color,pos:Vector3,gr:Vector3,rot:=Basis(),k:=0.03):L.box(T(c),pos,gr,rot,k)
# Fassaden mit eigener Wandtextur (Putz mit Körnung, Sichtbeton, Bruchstein) statt glatter Volltonfarbe
var _WM:={}
func _W(c:Color,art:="putz")->Material:
	var k=art+c.to_html()
	if not _WM.has(k):
		if art=="stein":_WM[k]=L._shader(L.ZIEGEL,{"farbe":c,"fuge":c.darkened(0.35)})
		else:_WM[k]=L._shader(L.PUTZ,{"farbe":c})
	return _WM[k]
func _ef_fenster(pos:Vector3,yaw:float,laden:Color,b:=1.1,h:=1.5):
	var r=Basis(Vector3.UP,yaw);var vor=r*Vector3(0,0,1);var weiss=Color(0.95,0.94,0.9)
	_mb(weiss,pos+vor*0.06,Vector3(b+0.2,h+0.2,0.1),r,0.0)
	_mb(Color(0.14,0.2,0.28),pos+vor*0.1,Vector3(b,h,0.04),r,0.0)
	_mb(weiss,pos+vor*0.13,Vector3(0.07,h,0.04),r,0.0);_mb(weiss,pos+vor*0.13,Vector3(b,0.07,0.04),r,0.0)
	_mb(weiss,pos+vor*0.12+Vector3(0,-h*0.5-0.1,0),Vector3(b+0.4,0.08,0.22),r,0.0)
	# Fensterläden liegen an der Wand an (vorher 5,5 cm Luft dahinter)
	for sx in [-1.0,1.0]:_mb(laden,pos+vor*0.035+r*Vector3(sx*(b*0.5+0.33),0,0),Vector3(0.42,h+0.1,0.05),r,0.015)
func _k_einfam(i:int,lang:bool):
	var d=24.0 if lang else 16.0
	var gras=[Color(0.42,0.6,0.28),Color(0.46,0.62,0.3),Color(0.4,0.56,0.27)][i%3]
	_boden(12,d,gras)
	var wand=EF_WAND[i];var laden=EF_LADEN[i];var dach=[Color(0.42,0.36,0.33),Color(0.35,0.36,0.4),Color(0.45,0.3,0.26)][i%3]
	var zwei=i%3!=2
	var weiss=Color(0.95,0.94,0.9);var stein=Color(0.55,0.54,0.52)
	var B:=9.0;var TT:=9.0;var H:=6.2 if zwei else 3.4;var DH:=3.2
	var c=_P(-0.6,0,4.6+TT*0.5)   # Hausmitte am Boden, Vorderseite (+z) zur Straße
	# Sockel, Wände, Giebel
	_mb(stein,c+Vector3(0,0.35,0),Vector3(B+0.2,0.7,TT+0.2))
	_mb(wand,c+Vector3(0,0.7+H*0.5,0),Vector3(B,H,TT),Basis(),0.05)
	K.haupt(c+Vector3(0,0.7+H*0.5,0),Vector3(B,H,TT),Basis(),wand,dach,0,false)
	for sx in [-1.0,1.0]:
		var x=sx*B*0.5;var y0=0.7+H
		var a=c+Vector3(x,y0,-TT*0.5);var b=c+Vector3(x,y0,TT*0.5);var t=c+Vector3(x,y0+DH,0)
		var st=L._st(T(wand));L._tri(st,a,b,t,Vector3(sx,0,0))
	for sx in [-1.0,1.0]:
		for sz in [-1.0,1.0]:_mb(weiss,c+Vector3(sx*B*0.5,0.7+H*0.5,sz*TT*0.5),Vector3(0.22,H,0.22),Basis(),0.0)
	if zwei:_mb(weiss,c+Vector3(0,0.7+3.1,TT*0.5+0.02),Vector3(B,0.18,0.06),Basis(),0.0)
	# Satteldach mit Überstand, weiße Blenden, First
	var w=atan2(DH,TT*0.5);var lg=sqrt(DH*DH+TT*TT*0.25)+0.7
	for sz in [-1.0,1.0]:
		var r=Basis(Vector3.RIGHT,sz*w)
		_mb(dach,c+Vector3(0,0.7+H+DH*0.5+0.12,sz*(TT*0.25+0.12)),Vector3(B+1.0,0.22,lg),r,0.04)
		_mb(weiss,c+Vector3(0,0.7+H-0.1,sz*(TT*0.5+0.55)),Vector3(B+1.0,0.25,0.1),Basis(),0.0)
		for sx in [-1.0,1.0]:_mb(weiss,c+Vector3(sx*(B*0.5+0.5),0.7+H+DH*0.5,sz*TT*0.25),Vector3(0.12,0.3,lg),r,0.0)
	_mb(dach.darkened(0.2),c+Vector3(0,0.7+H+DH+0.18,0),Vector3(B+1.0,0.2,0.4),Basis(),0.0)
	# Schornstein
	_mb(Color(0.62,0.3,0.24),c+Vector3(B*0.3,0.7+H+DH*0.6,-TT*0.15),Vector3(1.0,DH+1.6,1.0))
	_mb(stein,c+Vector3(B*0.3,0.7+H+DH*1.1+0.85,-TT*0.15),Vector3(1.2,0.15,1.2),Basis(),0.0)
	# Fenster
	for x in [-2.6,2.6]:_ef_fenster(c+Vector3(x,2.2,TT*0.5),0.0,laden)
	if zwei:
		for x in [-2.6,0.0,2.6]:_ef_fenster(c+Vector3(x,5.2,TT*0.5),0.0,laden)
	for sz in [-2.3,2.3]:
		for sx in [-1.0,1.0]:
			_ef_fenster(c+Vector3(sx*B*0.5,2.2,sz),sx*PI*0.5,laden)
			if zwei:_ef_fenster(c+Vector3(sx*B*0.5,5.2,sz),sx*PI*0.5,laden)
	# Haustür
	_mb(weiss,c+Vector3(0,1.85,TT*0.5+0.05),Vector3(1.3,2.4,0.1),Basis(),0.0)
	_mb(Color(0.38,0.24,0.16),c+Vector3(0,1.8,TT*0.5+0.1),Vector3(1.0,2.2,0.06),Basis(),0.0)
	# Veranda: Boden, Pfosten, Geländer, Dach, Treppe
	var vz=TT*0.5+1.4
	_mb(Color(0.55,0.4,0.28),c+Vector3(0,0.65,vz),Vector3(B-0.6,0.18,2.8))
	L.koll_box(c+Vector3(0,0.37,vz),Vector3(B-0.6,0.74,2.8))
	for x in [-B*0.5+0.5,-1.0,1.0,B*0.5-0.5]:_mb(weiss,c+Vector3(x,0.7+1.4,vz+1.25),Vector3(0.18,2.8,0.18))
	_mb(dach,c+Vector3(0,3.75,vz+0.2),Vector3(B-0.2,0.15,3.4),Basis(Vector3.RIGHT,0.18))
	_mb(weiss,c+Vector3(0,3.5,vz+1.7),Vector3(B-0.2,0.25,0.08),Basis(),0.0)
	for sx in [-1.0,1.0]:
		var lb=B*0.5-2.2;var x0=sx*(B*0.25+0.6)
		_mb(weiss,c+Vector3(x0,1.65,vz+1.25),Vector3(lb,0.08,0.08),Basis(),0.0)
		_mb(weiss,c+Vector3(x0,0.85,vz+1.25),Vector3(lb,0.06,0.06),Basis(),0.0)
		for k in int(lb/0.4):_mb(weiss,c+Vector3(x0-lb*0.5+0.2+k*0.4,1.25,vz+1.25),Vector3(0.05,0.8,0.05),Basis(),0.0)
	for k in 3:_mb(Color(0.6,0.45,0.32),c+Vector3(0,0.5-k*0.2,vz+1.6+k*0.32),Vector3(2.0,0.2,0.34))
	# Gartenweg, Einfahrt, Briefkasten, Zaun
	_mb(Color(0.68,0.66,0.62),_P(-0.6,0.01,2.0),Vector3(1.3,0.04,3.6),Basis(),0.0)
	var ex=4.9
	_mb(Color(0.42,0.41,0.39),_P(ex,0.01,d*0.5),Vector3(2.4,0.04,d),Basis(),0.0)
	_mb(Color(0.35,0.26,0.18),_P(1.2,0.55,0.6),Vector3(0.1,1.1,0.1),Basis(),0.0)
	_mb(Color(0.25,0.3,0.42),_P(1.2,1.2,0.6),Vector3(0.3,0.3,0.55))
	if i%2==0:
		for k in 14:_mb(weiss,_P(-5.8+k*0.36,0.45,0.25),Vector3(0.1,0.9,0.05),Basis(),0.0)
		_mb(weiss,_P(-3.45,0.7,0.25),Vector3(4.8,0.08,0.06),Basis(),0.0)
	# Holzhaus-Variante: Bretterverkleidung (waagerechte Leisten) und Spitzgaube im Dach
	if i%4==3:
		var holz=wand.darkened(0.25)
		for k in int(H/0.45):
			for sz in [-1.0,1.0]:_mb(holz,c+Vector3(0,0.9+k*0.45,sz*(TT*0.5+0.015)),Vector3(B+0.02,0.05,0.03),Basis(),0.0)
			for sx in [-1.0,1.0]:_mb(holz,c+Vector3(sx*(B*0.5+0.015),0.9+k*0.45,0),Vector3(0.03,0.05,TT+0.02),Basis(),0.0)
		var g=c+Vector3(-1.5,0.7+H+DH*0.35,TT*0.25+0.4)
		_mb(wand,g,Vector3(1.8,1.4,1.6),Basis(),0.03)
		_ef_fenster(g+Vector3(0,0,0.8),0.0,laden,0.8,0.9)
		var st=L._st(T(dach))
		L._tri(st,g+Vector3(-1.1,0.7,0.9),g+Vector3(1.1,0.7,0.9),g+Vector3(0,1.5,0.9),Vector3(0,0,1))
		for sx in [-1.0,1.0]:_mb(dach,g+Vector3(sx*0.6,1.1,0.0),Vector3(1.3,0.12,2.0),Basis(Vector3.FORWARD,sx*0.6),0.03)
	# Carport am Ende der Einfahrt (lange Grundstücke), Gartentisch mit Schirm oder Schaukel
	if lang:
		for x in [ex-1.2,ex+1.2]:
			for z in [d*0.5-2.0,d*0.5+3.0]:_mb(Color(0.4,0.3,0.22),_P(x,1.2,z),Vector3(0.15,2.4,0.15),Basis(),0.0)
		_mb(dach,_P(ex,2.45,d*0.5+0.5),Vector3(3.0,0.12,5.6),Basis(),0.03)
	if i%2==1:
		var gp=_P(-3.0,0,d-2.8)
		L.zyl(T(Color(0.95,0.95,0.92)),gp,gp+Vector3(0,0.75,0),0.6,1.0)
		L.zyl(T(Color(0.9,0.9,0.88)),gp,gp+Vector3(0,2.2,0),0.04,1.0)
		# Schirm als flacher Kegel (die abgeplattete Kugel hatte senkrechte Randflächen ohne Halt: Wand_schwebt)
		var sm=L._st(T([Color(0.85,0.3,0.25),Color(0.25,0.5,0.75)][i%4/2]))
		var sp=gp+Vector3(0,2.42,0)
		for a in 10:
			var w0=a*TAU/10.0;var w1=(a+1)*TAU/10.0
			var r0=gp+Vector3(cos(w0)*1.3,2.12,sin(w0)*1.3);var r1=gp+Vector3(cos(w1)*1.3,2.12,sin(w1)*1.3)
			L._tri(sm,sp,r0,r1,Vector3.UP);L._tri(sm,sp,r1,r0,Vector3.DOWN)
	else:
		var sp=_P(2.5,0,d-3.0)
		for sx in [-1.0,1.0]:_mb(Color(0.45,0.32,0.2),sp+Vector3(sx*1.0,1.0,0),Vector3(0.12,2.0,0.12),Basis(Vector3.FORWARD,sx*0.15),0.0)
		_mb(Color(0.45,0.32,0.2),sp+Vector3(0,2.0,0),Vector3(2.4,0.12,0.12),Basis(),0.0)
		_mb(Color(0.3,0.3,0.32),sp+Vector3(0,0.55,0),Vector3(0.6,0.06,0.3),Basis(),0.0)
func _k_trailer(i:int):
	_boden(12,16,Color(0.62,0.52,0.36))
	var c=_P(-1.0,0,8.0);var al=T([Color(0.82,0.82,0.8),Color(0.85,0.8,0.65),Color(0.7,0.78,0.8),Color(0.8,0.7,0.6),Color(0.78,0.84,0.76),Color(0.9,0.88,0.84)][i])
	var b=Basis(Vector3.UP,PI*0.5)
	L.box(al,c+Vector3(0,1.85,0),Vector3(2.6,2.3,9.5),b,0.05)
	for sz in [-1,1]:L.zyl(al,c+Vector3(sz*4.75,0.7,-1.3),c+Vector3(sz*4.75,0.7,1.3),1.15,1.03)
	L.box(T(Color(0.6,0.15,0.12) if i%2 else Color(0.2,0.35,0.6)),c+Vector3(0,1.7,1.32),Vector3(9.5,0.25,0.02),b.rotated(Vector3.UP,PI*0.5),0.0)
	for k in 3:L.box(L.M.glas[0],c+Vector3(-3+k*2.6,2.0,1.32),Vector3(1.0,0.6,0.04),Basis(),0.0)
	L.box(T(Color(0.4,0.3,0.2)),c+Vector3(2.4,1.3,1.32),Vector3(0.8,1.8,0.04),Basis(),0.0)
	for k in 4:L.box(L.M.stein_d,c+Vector3(-3.5+k*2.3,0.3,0),Vector3(0.5,0.6,0.5),Basis(),0.0)
	K.haupt(c+Vector3(0,1.85,0),Vector3(9.5,2.3,2.6),Basis(),Color(0.8,0.8,0.78),Color(0.75,0.75,0.73),0,false)
	if i%2==0:
		L.box(T(Color(0.85,0.7,0.2)),c+Vector3(0,2.6,2.6),Vector3(5,0.06,2.6),Basis(Vector3(1,0,0),0.12),0.02)
		for sx in [-2.4,2.4]:L.zyl(L.M.metall,c+Vector3(sx,0,3.8),c+Vector3(sx,2.4,3.8),0.04,1.1)
	L._sofa(_P(-3,0.55,3),0.0)
	if i%3==0:GL.auto_wrack(_P(3.5,0,4.0),rng.randf_range(0,PI))
	else:GL.reifen(_P(4,0,3),3)
	GL.muellsack(_P(-5,0,2));L._zaun(_P(-6,0,0.2),_P(2,0,0.2),1.2);L.koll_box(_P(-2,0.6,0.2),Vector3(8,1.2,0.1))
	if i==4:
		for k in 3:L.box(T(GL.SPRAY[k]),_P(-4+k*0.6,1.2,5.5),Vector3(0.5,0.4,0.04),Basis(),0.0)   # Flaggen/Wäsche
func _k_bar(i:int):
	_boden(16,16,Color(0.6,0.5,0.35))
	var c=_P(0,0,9);var holz=T(Color(0.45,0.3,0.18))
	L.box(holz,c+Vector3(0,2.2,0),Vector3(12,4.4,10),Basis(),0.05);K.haupt(c+Vector3(0,2.2,0),Vector3(12,4.4,10),Basis(),Color(0.45,0.3,0.18))
	L.box(holz,c+Vector3(0,5.5,4.95),Vector3(12,2.2,0.2),Basis(),0.03)
	L.box(T(Color(0.25,0.2,0.15)),c+Vector3(0,4.5,1),Vector3(12.4,0.3,11),Basis(),0.03)
	L.box(T(Color(0.2,0.15,0.1)),c+Vector3(0,1.2,5.03),Vector3(1.8,2.4,0.05),Basis(),0.0)
	L.box(T(Color(0.15,0.1,0.08)),c+Vector3(0,2.9,6.5),Vector3(12,0.15,3),Basis(),0.03)
	for sx in [-5.5,-2,2,5.5]:L.zyl(holz,c+Vector3(sx,0,7.8),c+Vector3(sx,2.9,7.8),0.12,1.1)
	GL.label(["SALOON","DUSTY'S BAR"][i],c+Vector3(0,5.5,5.1),Basis(),0.016,Color(1,0.3,0.25),Color(0.1,0.05,0.0),10.0)
	L._park(Transform3D(Basis(Vector3.UP,PI*0.5),_P(-5,0,2.5)),"c_suv");L._park(Transform3D(Basis(Vector3.UP,PI*0.45),_P(4,0,2.8)),"c_muscle")
func _k_tanke():
	L.box(L.M.asphalt,_P(0,-0.055,11),Vector3(26,0.16,22),Basis(),0.0);_rand(26,22,0.025,L.M.asphalt)
	var c=_P(0,0,8);var rot=T(Color(0.85,0.15,0.12))
	L.box(L.M.weiss,c+Vector3(0,5.6,0),Vector3(14,0.8,9),Basis(),0.04);L.box(rot,c+Vector3(0,5.6,4.52),Vector3(14,0.5,0.05),Basis(),0.0)
	for sx in [-5,5]:
		for sz in [-3,3]:L.zyl(L.M.weiss,c+Vector3(sx,0,sz),c+Vector3(sx,5.2,sz),0.25,1.1);L.PFOSTEN.append([c+Vector3(sx,0,sz),0.25,5.2])
	for sx in [-2.5,2.5]:L.box(rot,c+Vector3(sx,0.8,0),Vector3(0.9,1.6,0.6),Basis(),0.03);L.koll_box(c+Vector3(sx,0.8,0),Vector3(0.9,1.6,0.6))
	var s=_P(0,0,18.5)
	L.box(L.M.putz[0],s+Vector3(0,2,0),Vector3(14,4,6),Basis(),0.04);K.haupt(s+Vector3(0,2,0),Vector3(14,4,6),Basis(),Color(0.9,0.88,0.8))
	L.box(L.M.glas[1],s+Vector3(0,1.6,3.02),Vector3(10,2.2,0.05),Basis(),0.0)
	L.zyl(L.M.metall,_P(-11,0,2),_P(-11,8,2),0.2,1.1);L.box(rot,_P(-11,8.5,2),Vector3(3,2,0.4),Basis(),0.03)
	GL.label("TANKE",_P(-11,8.5,2.25),Basis(),0.012,Color(1,1,1),Color(0.3,0,0),2.7);GL.label("SPRIT · SNACKS",c+Vector3(0,5.6,4.6),Basis(),0.008,Color(1,1,1),Color(0.3,0,0),9.0)
	K.LOD.append([Transform3D(Basis(),c+Vector3(0,5.6,0)),Vector3(14,0.8,9),Color(0.95,0.95,0.95),Color(0,0,0,0)])
func _k_scheune(i:int):
	_boden(24,28,Color(0.55,0.5,0.32))
	var c=_P(-2,0,15);var rot=T(Color(0.62,0.16,0.12))
	L.box(rot,c+Vector3(0,3.5,0),Vector3(12,7,18),Basis(),0.05)
	for sx in [-1,1]:L.box(T(Color(0.3,0.28,0.27)),c+Vector3(sx*3.4,8.4,0),Vector3(7.6,0.25,19),Basis(Vector3(0,0,1),-sx*0.55),0.03)
	L.box(L.M.weiss,c+Vector3(0,2.6,9.03),Vector3(5,5.2,0.05),Basis(),0.0);L.box(rot,c+Vector3(0,2.6,9.06),Vector3(4.6,4.8,0.05),Basis(),0.0)
	K.haupt(c+Vector3(0,4,0),Vector3(12,8,18),Basis(),Color(0.62,0.16,0.12),Color(0.3,0.28,0.27),1,false)
	if i==0:
		var s=_P(8,0,18);L.zyl(L.M.metall,s,s+Vector3(0,12,0),2.4,1.04);L.kugel(L.M.metall,s+Vector3(0,12,0),Vector3(2.4,1.2,2.4))
		L.PFOSTEN.append([s,2.4,12.0]);K.LOD.append([Transform3D(Basis(),s+Vector3(0,6,0)),Vector3(4.8,12,4.8),Color(0.7,0.72,0.74),Color(0,0,0,0)])
	else:
		for k in 5:L.zyl(T(Color(0.85,0.75,0.4)),_P(8,0.6,6+k*2.5),_P(8.01,0.6,6+k*2.5)+Vector3(0,0,0.01)+Vector3(1.2,0,0),0.6,1.0)
	L._zaun(_P(-12,0,0.2),_P(12,0,0.2),1.3);L.koll_box(_P(0,0.65,0.2),Vector3(24,1.3,0.1))
	L._park(Transform3D(Basis(Vector3.UP,PI*0.8),_P(6,0,5)),"c_suv")
func _k_feld(i:int):
	var farben=[[Color(0.85,0.75,0.3),Color(0.75,0.65,0.25)],[Color(0.45,0.6,0.25),Color(0.38,0.5,0.2)],[Color(0.55,0.42,0.28),Color(0.45,0.35,0.22)]][i]
	# Ackerboden unter den Reihen (sonst sieht man zwischen den Reihen den Platz-Belag)
	L.box(T(Color(0.4,0.3,0.2)),_P(0,-0.65,14.65),Vector3(29.4,1.4,29.3),Basis(),0.0)
	_rand(29.4,29.3,0.05,T(Color(0.4,0.3,0.2)))
	for k in 15:L.box(T(farben[k%2]),_P(0,0.05+0.15*(k%2),1+k*1.95),Vector3(29,0.3,1.95),Basis(),0.0)
	L._zaun(_P(-15,0,0.2),_P(15,0,0.2),1.2)
func _k_wasserturm():
	var c=_P(0,0,5)
	for sx in [-1.8,1.8]:
		for sz in [-1.8,1.8]:L.zyl(L.M.metall,c+Vector3(sx,0,sz),c+Vector3(sx*0.7,14,sz*0.7),0.15,1.1)
	L.zyl(T(Color(0.62,0.6,0.55)),c+Vector3(0,14,0),c+Vector3(0,19,0),3.2,1.03);L.hex(T(Color(0.5,0.48,0.45)),[c+Vector3(-3.2,19,-3.2),c+Vector3(3.2,19,-3.2),c+Vector3(3.2,19,3.2),c+Vector3(-3.2,19,3.2),c+Vector3(-0.1,21,-0.1),c+Vector3(0.1,21,-0.1),c+Vector3(0.1,21,0.1),c+Vector3(-0.1,21,0.1)],0.03)
	GL.label("STAUBWINKEL",c+Vector3(0,16.5,3.25),Basis(),0.014,Color(0.25,0.2,0.15),Color(0.8,0.75,0.6),4.6)
	L.PFOSTEN.append([c,1.6,14.0]);K.LOD.append([Transform3D(Basis(),c+Vector3(0,16.5,0)),Vector3(6.4,5,6.4),Color(0.62,0.6,0.55),Color(0,0,0,0)])
# ---------------- Landschafts-Bausätze (Mitte im Ursprung) ----------------
func _k_laub(i:int):
	var h=[4.5,6.0,7.5,5.2][i];var p=Vector3(0,KB,0)
	var laub=[T(Color(0.3,0.56,0.22)),T(Color(0.38,0.64,0.24)),T(Color(0.24,0.48,0.22)),T(Color(0.62,0.6,0.2))][i]
	var laub2=T([Color(0.36,0.62,0.26),Color(0.3,0.55,0.2),Color(0.3,0.56,0.26),Color(0.75,0.5,0.18)][i])
	L.zyl(L.M.rinde,p,p+Vector3(0.1,h*0.7,0.05),0.18+h*0.012,1.25)
	L.zyl(L.M.rinde,p+Vector3(0,h*0.45,0),p+Vector3(0.9,h*0.8,0.3),0.08,1.3)
	var c=p+Vector3(0.1,h*0.78,0.05);var r=h*0.32
	L.kugel(laub,c,Vector3(r,r*0.85,r),1.06)
	L.kugel(laub2,c+Vector3(r*0.6,r*0.25,0.2),Vector3(r*0.7,r*0.6,r*0.7),1.06)
	L.kugel(laub,c+Vector3(-r*0.55,r*0.15,-r*0.3),Vector3(r*0.65,r*0.55,r*0.65),1.06)
	L.PFOSTEN.append([p,0.3,3.0])
func _k_nadel(i:int):
	var h=[7.0,9.5,5.5][i];var p=Vector3(0,KB,0);var g=T([Color(0.16,0.38,0.22),Color(0.2,0.42,0.24),Color(0.14,0.34,0.2)][i])
	L.zyl(L.M.rinde,p,p+Vector3(0,h*0.35,0),0.16+h*0.01,1.25)
	for k in 3:
		var y=h*(0.22+k*0.24);var r=h*(0.3-k*0.07)
		var cm=CylinderMesh.new();cm.top_radius=0.02;cm.bottom_radius=r;cm.height=h*0.42;cm.radial_segments=8;cm.rings=1
		L.mesh(g,cm,Transform3D(Basis(),p+Vector3(0,y+h*0.21,0)),1.06)
	L.PFOSTEN.append([p,0.3,3.0])
func _k_gras(i:int):
	var g=T([Color(0.45,0.7,0.28),Color(0.55,0.72,0.3),Color(0.7,0.68,0.35)][i])
	for k in 9:
		var a=k*2.4;var r=0.25+k*0.07;var h=0.5+rng.randf()*0.5
		L.box(g,Vector3(cos(a)*r,KB+h*0.5-0.05,sin(a)*r),Vector3(0.06,h,0.22),Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,rng.randf_range(-0.3,0.3)),0.0)
	if i==1:
		for k in 3:L.kugel(T(Color(0.95,0.85,0.2) if k%2==0 else Color(0.9,0.4,0.5)),Vector3(cos(k*2.1)*0.5,KB+0.75,sin(k*2.1)*0.5),Vector3(0.09,0.09,0.09),1.0)
func _k_stein(i:int):
	var f=T([Color(0.58,0.57,0.55),Color(0.5,0.49,0.47),Color(0.66,0.64,0.6)][i])
	var n=[1,2,3][i]
	for k in n:L.kugel(f,Vector3(k*0.8-0.6,KB+0.25,k*0.3),Vector3(0.9,0.6+k*0.15,0.75)*rng.randf_range(0.7,1.3),1.06)
	if i==2:L.koll_box(Vector3(0,KB+0.5,0),Vector3(2.2,1.0,1.6))
func _k_fernbaum(nadel:bool):
	# grobe Silhouette für die Ferne: 8-Eck-Kegel bzw. Kugel, ohne Kontur
	var g=T(Color(0.18,0.4,0.23) if nadel else Color(0.3,0.55,0.24))
	if nadel:
		var cm=CylinderMesh.new();cm.top_radius=0.0;cm.bottom_radius=2.6;cm.height=8.0;cm.radial_segments=6;cm.rings=1
		L.mesh(g,cm,Transform3D(Basis(),Vector3(0,KB+4.6,0)),1.0)
	else:
		var sm=SphereMesh.new();sm.radius=2.0;sm.height=3.6;sm.radial_segments=6;sm.rings=3
		L.mesh(g,sm,Transform3D(Basis(),Vector3(0,KB+4.4,0)),1.0)
		L.box(L.M.rinde,Vector3(0,KB+1.4,0),Vector3(0.4,2.8,0.4),Basis(),0.0)
func _k_hochstand():
	var holz=T(Color(0.45,0.32,0.2));var dunkel=T(Color(0.3,0.21,0.13));var p=Vector3(0,KB,0)
	for sx in [-1,1]:
		for sz in [-1,1]:L.zyl(holz,p+Vector3(sx*1.1,0,sz*1.1),p+Vector3(sx*0.75,4.0,sz*0.75),0.1,1.2)
	L.box(holz,p+Vector3(0,4.05,0),Vector3(1.9,0.15,1.9),Basis(),0.04)
	L.box(holz,p+Vector3(0,4.6,0.8),Vector3(1.9,1.0,0.08),Basis(),0.03)
	L.box(holz,p+Vector3(0.9,4.6,0),Vector3(0.08,1.0,1.9),Basis(),0.03);L.box(holz,p+Vector3(-0.9,4.6,0),Vector3(0.08,1.0,1.9),Basis(),0.03)
	L.box(holz,p+Vector3(0,4.4,-0.9),Vector3(1.9,0.6,0.08),Basis(),0.03)
	for sx in [-1,1]:L.box(holz,p+Vector3(sx*0.9,5.6,0),Vector3(0.1,1.2,0.1),Basis(),0.0)
	L.box(dunkel,p+Vector3(0,6.25,0),Vector3(2.3,0.12,2.3),Basis(Vector3.RIGHT,0.15),0.04)
	# Leiter
	for sx in [-1,1]:L.zyl(holz,p+Vector3(sx*0.3,0,-2.4),p+Vector3(sx*0.3,4.0,-0.95),0.05,1.2)
	for k in 9:
		var t=(k+0.5)/9.0;L.box(holz,p+Vector3(0,4.0*t,-2.4+1.45*t),Vector3(0.6,0.06,0.08),Basis(),0.0)
	L.PFOSTEN.append([p,0.9,4.0])
	K.LOD.append([Transform3D(Basis(),p+Vector3(0,4.6,0)),Vector3(1.9,1.2,1.9),Color(0.45,0.32,0.2),Color(0.3,0.21,0.13)])
func _k_schrott():
	var p=Vector3(0,KB,0);var w=38.0;var d=30.0
	L.box(T(Color(0.45,0.4,0.33)),p+Vector3(0,-0.05,0),Vector3(w,0.14,d),Basis(),0.0)
	# Wellblechzaun mit Tor
	var blech=[T(Color(0.55,0.5,0.42)),T(Color(0.5,0.38,0.3)),T(Color(0.42,0.45,0.43))]
	var x=-w*0.5
	while x<w*0.5:
		var b=blech[int(abs(x))%3]
		L.box(b,p+Vector3(x+1.0,1.25,-d*0.5),Vector3(2.0,2.5,0.08),Basis(),0.03)
		if abs(x+1.0)>4.0:L.box(b,p+Vector3(x+1.0,1.25,d*0.5),Vector3(2.0,2.5,0.08),Basis(),0.03)
		x+=2.0
	var z=-d*0.5
	while z<d*0.5:
		for sx in [-1,1]:L.box(blech[int(abs(z))%3],p+Vector3(sx*w*0.5,1.25,z+1.0),Vector3(0.08,2.5,2.0),Basis(),0.03)
		z+=2.0
	L.koll_box(p+Vector3(0,1.25,-d*0.5),Vector3(w,2.5,0.3))
	for sx in [-1,1]:L.koll_box(p+Vector3(sx*w*0.5,1.25,0),Vector3(0.3,2.5,d));L.koll_box(p+Vector3(sx*(w*0.25+2.0),1.25,d*0.5),Vector3(w*0.5-4.0,2.5,0.3))
	# Wrackstapel (gepresste Autos)
	var farben=[Color(0.6,0.2,0.15),Color(0.25,0.35,0.5),Color(0.75,0.7,0.6),Color(0.3,0.45,0.3),Color(0.55,0.45,0.25),Color(0.35,0.32,0.3)]
	for st in 7:
		var sx=-w*0.5+5.0+(st%4)*7.5;var sz=-d*0.5+4.0+(st/4)*9.0
		var n=rng.randi_range(2,5)
		for k in n:
			var c=farben[rng.randi()%farben.size()]*rng.randf_range(0.7,1.0);c.a=1.0
			L.box(T(c),p+Vector3(sx+rng.randf_range(-0.3,0.3),0.35+k*0.72,sz),Vector3(4.0,0.7,1.9),Basis(Vector3.UP,rng.randf_range(-0.15,0.15)),0.03)
		L.koll_box(p+Vector3(sx,n*0.36,sz),Vector3(4.2,n*0.72,2.0))
	# Reifenberg, Autowracks mit Rädern, Kran, Hütte
	for k in 14:L.zyl(T(Color(0.08,0.08,0.08)),p+Vector3(10.0+rng.randf_range(-2,2),0.15+k*0.12,8.0+rng.randf_range(-2,2)),p+Vector3(10.0+rng.randf_range(-2,2),0.4+k*0.12,8.0+rng.randf_range(-2,2)),0.4,1.1)
	for k in 3:
		var wx=-6.0+k*6.0;var c2=T(farben[k+2])
		L.box(c2,p+Vector3(wx,0.75,9.0),Vector3(1.8,0.8,4.2),Basis(Vector3.UP,0.3*k),0.04)
		L.box(c2,p+Vector3(wx,1.35,9.2),Vector3(1.6,0.6,2.2),Basis(Vector3.UP,0.3*k),0.04)
		L.koll_box(p+Vector3(wx,0.8,9.0),Vector3(1.9,1.6,4.3),Basis(Vector3.UP,0.3*k))
	var gelb=T(Color(0.9,0.7,0.12))
	L.box(gelb,p+Vector3(14,0.8,-8),Vector3(3.0,1.6,4.5),Basis(),0.04);L.box(gelb,p+Vector3(14,2.2,-7),Vector3(2.0,1.4,2.0),Basis(),0.04)
	L.zyl(gelb,p+Vector3(14,2.8,-8),p+Vector3(9,9,-8),0.25,1.2);L.zyl(gelb,p+Vector3(9,9,-8),p+Vector3(6,5,-8),0.18,1.2)
	L.koll_box(p+Vector3(14,1.2,-8),Vector3(3,2.4,4.5))
	GL.huette(p+Vector3(-14,0,-9),6.0,4.5,2.8,0.0,Color(0.52,0.45,0.38))
	var schild=Label3D.new();schild.text="SCHROTT\nANKAUF";schild.font_size=96;schild.pixel_size=0.012;schild.modulate=Color(1,0.85,0.2);schild.outline_size=18
	L.welt.add_child(schild);schild.position=p+Vector3(4.5,2.0,d*0.5+0.1)
	K.LOD.append([Transform3D(Basis(),p+Vector3(0,1.25,0)),Vector3(w,2.5,d),Color(0.55,0.5,0.42),Color(0.45,0.4,0.33)])
func _k_camp():
	var p=Vector3(0,KB,0)
	var farben=[Color(0.85,0.45,0.15),Color(0.25,0.45,0.7),Color(0.4,0.55,0.25)]
	for k in 3:
		var c=p+Vector3(-4.0+k*4.0,0,-2.5+(k%2)*1.5);var m=T(farben[k])
		var cm=CylinderMesh.new();cm.top_radius=0.0;cm.bottom_radius=1.4;cm.height=1.8;cm.radial_segments=4;cm.rings=1
		L.mesh(m,cm,Transform3D(Basis(Vector3.UP,PI*0.25+k*0.3).scaled(Vector3(1,1,1.6)),c+Vector3(0,0.9,0)),1.05)
	# Feuerstelle mit Steinring, Baumstämme zum Sitzen
	for k in 10:var a=TAU*k/10.0;L.kugel(T(Color(0.5,0.5,0.48)),p+Vector3(cos(a)*0.8,0.1,2.5+sin(a)*0.8),Vector3(0.22,0.15,0.2),1.0)
	L.kugel(T(Color(1.0,0.55,0.1)),p+Vector3(0,0.3,2.5),Vector3(0.35,0.4,0.35),1.0)
	for sx in [-1,1]:L.zyl(L.M.rinde,p+Vector3(sx*2.2,0.25,1.4),p+Vector3(sx*2.2,0.25,3.6),0.25,1.15)
	L.box(T(Color(0.3,0.3,0.32)),p+Vector3(4.5,0.35,3.0),Vector3(1.0,0.7,0.6),Basis(),0.03)
func _k_holzstapel():
	var p=Vector3(0,KB,0)
	for r in 4:
		for k in 6-r:L.zyl(L.M.rinde,p+Vector3(-2.4,0.3+r*0.5,-1.25+k*0.5+r*0.25),p+Vector3(2.4,0.3+r*0.5,-1.25+k*0.5+r*0.25),0.25,1.12)
	L.koll_box(p+Vector3(0,1.0,0),Vector3(4.8,2.0,3.0))

func _k_kaktus(i:int):
	var g=T(Color(0.25,0.5,0.25));var p=_P(0,0,2)
	var h=[3.5,5.0,2.5][i]
	L.zyl(g,p,p+Vector3(0,h,0),0.32,1.12);L.kugel(g,p+Vector3(0,h,0),Vector3(0.32,0.3,0.32))
	if i!=2:
		for sx in [-1,1]:
			var a=p+Vector3(sx*0.3,h*0.45,0);L.zyl(g,a,a+Vector3(sx*0.8,0,0),0.2,1.1);L.zyl(g,a+Vector3(sx*0.8,0,0),a+Vector3(sx*0.8,1.3,0),0.2,1.1)
	L.PFOSTEN.append([p,0.35,h])
func _k_fels(i:int):
	var f=T([Color(0.7,0.5,0.35),Color(0.6,0.45,0.35),Color(0.75,0.6,0.45)][i]);var p=_P(0,0,3)
	for k in 3:L.kugel(f,p+Vector3(rng.randf_range(-1.2,1.2),0.4,rng.randf_range(-1,1)),Vector3(1.6,1.0+k*0.4,1.4)*rng.randf_range(0.7,1.3))
	L.koll_box(p+Vector3(0,0.8,0),Vector3(3,1.6,2.6))
func _k_zellenblock():
	var c=_P(0,0,9);var grau=T(Color(0.68,0.68,0.66))
	L.box(grau,c+Vector3(0,5.5,0),Vector3(40,11,14),Basis(),0.05);K.haupt(c+Vector3(0,5.5,0),Vector3(40,11,14),Basis(),Color(0.68,0.68,0.66),Color(0.4,0.4,0.42),0,false)
	L.box(T(Color(0.4,0.4,0.42)),c+Vector3(0,11.2,0),Vector3(40.6,0.4,14.6),Basis(),0.03)
	for e in 3:
		for k in 14:
			var x=-18.5+k*2.85
			L.box(T(Color(0.15,0.15,0.18)),c+Vector3(x,2.2+e*3.4,7.03),Vector3(0.9,1.2,0.05),Basis(),0.0)
			for st in 3:L.box(L.M.metall,c+Vector3(x-0.3+st*0.3,2.2+e*3.4,7.07),Vector3(0.05,1.2,0.05),Basis(),0.0)
	GL.label("JVA RADEBERG – BLOCK %s"%["A","B","C"][rng.randi()%3],c+Vector3(0,9.6,7.1),Basis(),0.012,Color(0.15,0.15,0.18),Color(0.85,0.85,0.85),36.0)
func _k_knast_haupt():
	var c=_P(0,0,12);var beton=T(Color(0.74,0.72,0.68));var dunkel=T(Color(0.38,0.38,0.4))
	L.box(beton,c+Vector3(0,7,0),Vector3(60,14,20),Basis(),0.05);K.haupt(c+Vector3(0,7,0),Vector3(60,14,20),Basis(),Color(0.74,0.72,0.68),Color(0.38,0.38,0.4),0,false)
	L.box(beton,c+Vector3(0,10,0),Vector3(16,20,22),Basis(),0.05);K.haupt(c+Vector3(0,10,0),Vector3(16,20,22),Basis(),Color(0.74,0.72,0.68),Color(0.38,0.38,0.4),0,false)
	L.box(dunkel,c+Vector3(0,14.2,0),Vector3(60.6,0.4,20.6),Basis(),0.03);L.box(dunkel,c+Vector3(0,20.2,0),Vector3(16.6,0.4,22.6),Basis(),0.03)
	for e in 3:
		for k in 16:
			var x=-28.0+k*3.7
			if abs(x)<8.5:continue
			L.box(T(Color(0.15,0.16,0.2)),c+Vector3(x,2.5+e*4.0,10.03),Vector3(1.0,1.5,0.05),Basis(),0.0)
			for st in 3:L.box(L.M.metall,c+Vector3(x-0.32+st*0.32,2.5+e*4.0,10.07),Vector3(0.05,1.5,0.05),Basis(),0.0)
	for e in 4:L.box(L.M.glas[1],c+Vector3(0,3.0+e*4.2,11.03),Vector3(10,2.2,0.05),Basis(),0.0)
	L.box(T(Color(0.3,0.32,0.36)),c+Vector3(0,1.6,11.05),Vector3(4,3.2,0.08),Basis(),0.0)
	GL.label("JUSTIZVOLLZUGSANSTALT RADEBERG",c+Vector3(0,17.5,11.1),Basis(),0.016,Color(0.15,0.15,0.18),Color(0.9,0.9,0.88),15.5)
	L.zyl(L.M.metall,c+Vector3(-10,0,14),c+Vector3(-10,12,14),0.08,1.1);L.box(T(Color(0.1,0.1,0.1)),c+Vector3(-9.3,11.4,14),Vector3(1.4,0.5,0.03),Basis(),0.0)
	L.box(T(Color(0.8,0.1,0.1)),c+Vector3(-9.3,10.9,14),Vector3(1.4,0.5,0.03),Basis(),0.0);L.box(T(Color(0.95,0.8,0.1)),c+Vector3(-9.3,10.4,14),Vector3(1.4,0.5,0.03),Basis(),0.0)
	L.koll_box(c+Vector3(0,7,0),Vector3(60,14,20));L.koll_box(c+Vector3(0,10,0),Vector3(16,20,22))
func _k_sporthof():
	var c=_P(0,0,13);var boden=T(Color(0.55,0.32,0.25));var weiss=T(Color(0.95,0.95,0.95));var zaun=L.M.metall
	L.box(boden,c+Vector3(0,0.02,0),Vector3(30,0.06,20),Basis(),0.0)
	for z in [-9.5,9.5]:L.box(weiss,c+Vector3(0,0.06,z),Vector3(28,0.02,0.12),Basis(),0.0)
	for x in [-14.0,14.0,0.0]:L.box(weiss,c+Vector3(x,0.06,0),Vector3(0.12,0.02,19),Basis(),0.0)
	for sx in [-1,1]:
		L.zyl(zaun,c+Vector3(sx*12.5,0,0),c+Vector3(sx*12.5,3.6,0),0.08,1.1)
		L.box(weiss,c+Vector3(sx*12.2,3.4,0),Vector3(0.08,1.0,1.6),Basis(),0.02);L.zyl(T(Color(0.95,0.45,0.1)),c+Vector3(sx*11.8,3.05,-0.25),c+Vector3(sx*11.8,3.05,0.25),0.23,1.0)
	# Zaun rundum
	for k in 16:
		var a=TAU*k/16.0;var q=c+Vector3(cos(a)*16.5,0,sin(a)*12.0)
		L.zyl(zaun,q,q+Vector3(0,4,0),0.06,1.1)
	for sx in [-1,1]:L.box(T(Color(0.4,0.42,0.44,1)),c+Vector3(sx*16.0,2,0),Vector3(0.05,4,22),Basis(),0.0)
	# Hantelbank und Bänke
	for k in 3:L.box(T(Color(0.3,0.3,0.32)),c+Vector3(-8+k*8,0.45,11.5),Vector3(3,0.12,0.6),Basis(),0.02)
	L.zyl(L.M.metall,c+Vector3(10,0.9,-11),c+Vector3(12,0.9,-11),0.03,1.0)
	for sx in [10.0,12.0]:L.zyl(T(Color(0.1,0.1,0.1)),c+Vector3(sx,0.9,-11.2),c+Vector3(sx,0.9,-10.8),0.25,1.0)
func _k_torhaus():
	var c=_P(0,0,6);var beton=T(Color(0.7,0.7,0.68))
	L.box(beton,c+Vector3(-7,2.5,0),Vector3(6,5,8),Basis(),0.05);K.haupt(c+Vector3(-7,2.5,0),Vector3(6,5,8),Basis(),Color(0.7,0.7,0.68),Color(0.35,0.35,0.37),0,true)
	L.box(L.M.glas[0],c+Vector3(-7,3,4.03),Vector3(4,1.5,0.05),Basis(),0.0)
	L.box(T(Color(0.35,0.35,0.37)),c+Vector3(0,5.6,0),Vector3(20,0.5,9),Basis(),0.04)
	for sx in [-9.5,9.5,-4.0]:L.zyl(L.M.metall,c+Vector3(sx,0,-4),c+Vector3(sx,5.4,-4),0.15,1.1)
	# Schranke rot-weiß
	L.box(T(Color(0.2,0.2,0.2)),c+Vector3(-3.5,0.5,4),Vector3(0.5,1.0,0.5),Basis(),0.02)
	for k in 6:L.box(T(Color(0.9,0.1,0.1) if k%2==0 else Color(0.95,0.95,0.95)),c+Vector3(-2.6+k*1.0,1.0,4),Vector3(1.0,0.12,0.12),Basis(),0.0)
	GL.label("JVA – PFORTE",c+Vector3(-7,4.6,4.1),Basis(),0.01,Color(1,1,1),Color(0.1,0.15,0.3),5.5)
	L.koll_box(c+Vector3(-7,2.5,0),Vector3(6,5,8))
func _k_heliplatz():
	var c=_P(0,0,13);var beton=T(Color(0.5,0.5,0.48));var gelb=T(Color(0.95,0.8,0.15));var oliv=T(Color(0.32,0.35,0.21))
	L.zyl(beton,c,c+Vector3(0,0.08,0),11.0,1.0)
	L.zyl(gelb,c+Vector3(0,0.09,0),c+Vector3(0,0.1,0),9.5,1.0);L.zyl(beton,c+Vector3(0,0.1,0),c+Vector3(0,0.11,0),9.0,1.0)
	for x in [-2.0,2.0]:L.box(T(Color(1,1,1)),c+Vector3(x,0.12,0),Vector3(0.8,0.02,6),Basis(),0.0)
	L.box(T(Color(1,1,1)),c+Vector3(0,0.12,0),Vector3(4,0.02,0.8),Basis(),0.0)
	# abgestellter Transporthubschrauber
	var h=c+Vector3(0,0,0)
	L.box(oliv,h+Vector3(0,1.6,0),Vector3(2.4,2.2,6.5),Basis(),0.05);L.box(oliv,h+Vector3(0,1.9,6.0),Vector3(0.7,0.7,6.0),Basis(),0.04)
	L.box(oliv,h+Vector3(0,3.0,8.8),Vector3(0.2,2.0,1.2),Basis(),0.03);L.box(L.M.glas[0],h+Vector3(0,2.0,-3.3),Vector3(2.2,1.1,0.3),Basis(),0.0)
	for a in 2:L.box(T(Color(0.1,0.1,0.1)),h+Vector3(0,3.0,0),Vector3(0.4,0.06,14),Basis(Vector3.UP,PI*0.25+a*PI*0.5),0.0)
	for sx in [-1,1]:L.box(T(Color(0.1,0.1,0.1)),h+Vector3(sx*1.3,0.3,0),Vector3(0.12,0.12,5),Basis(),0.0)
	L.koll_box(h+Vector3(0,1.6,1),Vector3(2.5,2.4,8))
func _k_tanklager():
	var c=_P(0,0,9);var weiss=T(Color(0.9,0.9,0.88));var oliv=T(Color(0.35,0.38,0.24))
	for k in 3:
		var q=c+Vector3(-10+k*10,0,0)
		L.zyl(weiss,q,q+Vector3(0,7,0),4.0,1.05);L.zyl(T(Color(0.6,0.6,0.6)),q+Vector3(0,7,0),q+Vector3(0,7.6,0),4.1,1.03)
		L.box(T(Color(0.85,0.15,0.1)),q+Vector3(0,4,4.02),Vector3(2.2,0.6,0.05),Basis(),0.0)
		L.koll_box(q+Vector3(0,3.5,0),Vector3(7.5,7,7.5))
	L.zyl(L.M.metall,c+Vector3(-14,1,5),c+Vector3(14,1,5),0.25,1.05)
	L.box(oliv,c+Vector3(13,1.4,-6),Vector3(2.5,2.6,7),Basis(),0.04)
func _k_containerreihe():
	var c=_P(0,0,4);var farben=[Color(0.35,0.38,0.24),Color(0.3,0.33,0.22),Color(0.42,0.4,0.3)]
	for k in 6:
		for e in (2 if k%2==0 else 1):
			var q=c+Vector3(-16+k*6.4,1.3+e*2.6,0);L.box(T(farben[(k+e)%3]),q,Vector3(6,2.6,2.5),Basis(),0.04)
		L.koll_box(c+Vector3(-16+k*6.4,1.3*(2 if k%2==0 else 1),0),Vector3(6,2.6*(2 if k%2==0 else 1),2.5))

func _k_wachturm():
	var p=_P(0,0,2.5);var grau=T(Color(0.6,0.6,0.58))
	for sx in [-1.2,1.2]:
		for sz in [-1.2,1.2]:L.zyl(grau,p+Vector3(sx,0,sz),p+Vector3(sx,9,sz),0.2,1.1)
	L.box(grau,p+Vector3(0,10.2,0),Vector3(3.6,2.4,3.6),Basis(),0.04);L.box(L.M.glas[0],p+Vector3(0,10.4,1.82),Vector3(3.0,1.0,0.05),Basis(),0.0)
	L.box(T(Color(0.3,0.3,0.32)),p+Vector3(0,11.6,0),Vector3(4.2,0.3,4.2),Basis(),0.03)
	L.PFOSTEN.append([p,1.6,9.0]);K.LOD.append([Transform3D(Basis(),p+Vector3(0,10.2,0)),Vector3(3.6,2.4,3.6),Color(0.6,0.6,0.58),Color(0,0,0,0)])
func _k_kaserne():
	var c=_P(0,0,7);var oliv=T(Color(0.45,0.48,0.35))
	L.box(oliv,c+Vector3(0,2,0),Vector3(32,4,11),Basis(),0.05);K.haupt(c+Vector3(0,2,0),Vector3(32,4,11),Basis(),Color(0.45,0.48,0.35),Color(0.3,0.32,0.28),1,false)
	for sz in [-1,1]:L.box(T(Color(0.3,0.32,0.28)),c+Vector3(0,4.8,sz*2.9),Vector3(32.6,0.25,6.2),Basis(Vector3(1,0,0),sz*0.3),0.03)
	for k in 8:L.box(L.M.glas[0],c+Vector3(-14+k*4,2.2,5.53),Vector3(1.6,1.2,0.05),Basis(),0.0)
	L.box(T(Color(0.25,0.22,0.18)),c+Vector3(0,1.2,5.53),Vector3(1.6,2.4,0.05),Basis(),0.0)
	L.zyl(L.M.metall,_P(-14,0,1),_P(-14,9,1),0.08,1.1)
	L.box(T(Color(0.1,0.3,0.15)),_P(-13.2,8.4,1),Vector3(1.6,1.0,0.04),Basis(),0.0)
func _k_jet():
	var p=_P(0,0,9);var m=T(Color(0.45,0.48,0.5))
	L.kapsel(m,p+Vector3(0,1.6,-7),p+Vector3(0,1.6,7),0.9)
	L.hex(m,[p+Vector3(-0.8,1.4,-1),p+Vector3(0.8,1.4,-1),p+Vector3(7,1.4,-5),p+Vector3(-7,1.4,-5),p+Vector3(-0.8,1.6,-1),p+Vector3(0.8,1.6,-1),p+Vector3(7,1.5,-5),p+Vector3(-7,1.5,-5)],0.03)
	for sx in [-1,1]:L.box(m,p+Vector3(sx*1.0,3.0,-6),Vector3(0.15,2.4,2.4),Basis(Vector3(0,0,1),sx*0.3),0.03)
	L.box(L.M.glas[0],p+Vector3(0,2.3,4),Vector3(0.9,0.6,2.4),Basis(),0.0)
	for z in [-2.0,4.0]:L.zyl(L.M.dunkel,p+Vector3(0,0,z),p+Vector3(0,1.0,z),0.15,1.1)
	L.koll_box(p+Vector3(0,1.6,0),Vector3(2,2,14));K.LOD.append([Transform3D(Basis(),p+Vector3(0,1.6,0)),Vector3(2,2,14),Color(0.45,0.48,0.5),Color(0,0,0,0)])
func _k_panzer():
	var p=_P(0,0,4);var o=T(Color(0.4,0.42,0.3))
	L.box(o,p+Vector3(0,1.0,0),Vector3(3.4,1.2,7),Basis(),0.05);L.box(L.M.dunkel,p+Vector3(0,0.5,0),Vector3(3.6,0.9,6.4),Basis(),0.04)
	L.box(o,p+Vector3(0,2.0,-0.5),Vector3(2.2,0.9,3),Basis(),0.05);L.zyl(o,p+Vector3(0,2.0,1),p+Vector3(0,2.1,5.5),0.12,1.1)
	L.koll_box(p+Vector3(0,1.2,0),Vector3(3.6,2.4,7));K.LOD.append([Transform3D(Basis(),p+Vector3(0,1.2,0)),Vector3(3.4,2.2,7),Color(0.4,0.42,0.3),Color(0,0,0,0)])
func _k_radar():
	var p=_P(0,0,6);L.box(T(Color(0.5,0.52,0.45)),p+Vector3(0,1.5,0),Vector3(5,3,5),Basis(),0.04)
	L.zyl(L.M.metall,p+Vector3(0,3,0),p+Vector3(0,7,0),0.3,1.1)
	L.kugel(L.M.weiss,p+Vector3(0,9,0),Vector3(3,3,3));L.koll_box(p+Vector3(0,1.5,0),Vector3(5,3,5))
	K.LOD.append([Transform3D(Basis(),p+Vector3(0,9,0)),Vector3(5,5,5),Color(0.95,0.95,0.95),Color(0,0,0,0)])
func _k_wrackflieger():
	var p=_P(0,0,16);var m=T(Color(0.75,0.72,0.65));var r=T(Color(0.55,0.35,0.25))
	L.kapsel(m,p+Vector3(0,2.0,-12),p+Vector3(0,2.6,10),1.8)
	L.box(m,p+Vector3(-6,1.6,1),Vector3(11,0.35,4),Basis(Vector3(0,0,1),0.12),0.03)
	L.box(r,p+Vector3(5,0.6,1),Vector3(10,0.35,4),Basis(Vector3(0,0,1),-0.35),0.03)
	L.box(m,p+Vector3(0,5.5,-11),Vector3(0.35,5,3),Basis(Vector3(1,0,0),-0.3),0.03)
	L.koll_box(p+Vector3(0,2,0),Vector3(3.6,3.6,22));K.LOD.append([Transform3D(Basis(),p+Vector3(0,2,0)),Vector3(3.6,3.6,22),Color(0.75,0.72,0.65),Color(0,0,0,0)])

func fuellen():
	var n0=PLATZ.size()
	for j in range(0,GNX*GNZ):
		if MASKE[j]!=1 or rng.randf()>0.05:continue
		var w=Vector2(GX0+(j%GNX)*MST,GZ0+(j/GNX)*MST)+Vector2(rng.randf_range(-4,4),rng.randf_range(-4,4))
		var p=w-C
		if _belegt(p) or frei(p)<1.0 or frei(p)>45.0:continue
		var st=stil(p);var kit=_wahl(st,"busch");var k=K.KITS[kit]
		var ns=naechst(p);var tt:Vector2=ns[1] if ns[2]>=0 else Vector2(1,0);var nv=Vector2(-tt.y,tt.x)
		if ns[2]>=0 and (p-ns[0]).dot(nv)<0:nv=-nv;tt=-tt
		if _rechteck_ok(p,tt,nv,k.w,k.d):_belegen(p,tt,nv,k.w,k.d);_setzen(kit,p,tt,nv)
	print("NORD Füllstücke ",PLATZ.size()-n0)

# ---------------- Sonderorte ----------------
var KNAST_WAND:=[]   # für Geometrie
func _platz_bei(kit:String,welt:Vector2,yaw:float,flach:=-1.0):
	var k=K.KITS[kit];var aussen=Vector2(sin(yaw),cos(yaw));var n=-aussen;var t=Vector2(-n.y,n.x)
	var F0=welt-C-n*k.d*0.5;var F=F0;var frei=false
	# ganze Fläche prüfen, nicht nur die Mitte (Sonderort-Gebäude standen sonst in schon gesetzten Häusern);
	# ragt die Fläche in einen Gehwegstreifen, bis zu 6 m von der Straße weg rücken statt den Gehweg abzuschneiden
	for rueck in 5:
		F=F0+n*(rueck*1.5);var ok=true;var nur_band=true
		var x=-k.w*0.5+0.7
		while ok and x<=k.w*0.5-0.7+0.01:
			var z=0.3
			while z<=k.d-0.3+0.01:
				if _belegt(F+t*x+n*z):ok=false;nur_band=false;break
				z+=1.5
			x+=1.5
		# Gehwegband über den ganzen Umriss bis an die Kanten/Ecken prüfen (der Belegt-Test spart 0,7/0,3 m Rand aus;
		# so ragte eine Ecke bis 0,7 m in den Gehweg, der dort abgeschnitten wurde -> Rasen ohne Kollision am Gehweg)
		if ok:
			var nx=int(ceil(k.w/1.5));var nz=int(ceil(k.d/1.5))
			for ix in nx+1:
				for iz in nz+1:
					if not ok:break
					if _im_gehwegband(F+t*(-k.w*0.5+k.w*ix/nx)+n*(k.d*iz/nz)):ok=false
		if ok:frei=true;break
		if not nur_band:break
	if not frei:return
	_belegen(F,t,n,k.w,k.d)
	var xf=_setzen(kit,F,t,n)
	if flach>-1000.0:
		xf.origin.y=flach-H0-0.14;PLATZ[PLATZ.size()-1][1]=xf;TERR[TERR.size()-1][1]=flach
func _plateau(mitte:Vector2,rx:float,rz:float,h:float):
	for k in range(_kz(mitte.y-rz-60),_kz(mitte.y+rz+60)+1):
		for i in range(_ix(mitte.x-rx-60),_ix(mitte.x+rx+60)+1):
			if i<0 or k<0 or i>=GNX or k>=GNZ:continue
			var w=Vector2(GX0+i*MST,GZ0+k*MST);var e=Vector2((w.x-mitte.x)/rx,(w.y-mitte.y)/rz).length()
			var j=k*GNX+i
			if WASSER[j]==1:continue
			var t=clamp((e-1.0)*max(rx,rz)/60.0,0.0,1.0)
			var ziel=lerp(h,NAT[j],smoothstep(0.0,1.0,t))
			TH[j]=ziel;HS[j]=ziel
func plateaus():
	var kn=ORTE.knast[0];_plateau(kn,300,260,hs_welt(kn.x,kn.y))
	var mi=ORTE.militaer[0];_plateau(mi+Vector2(0,30),760,220,hs_welt(mi.x,mi.y-20))
	var wf=ORTE.wflug[0];_plateau(wf,520,90,hs_welt(wf.x,wf.y))
func sonderorte():
	var n0=PLATZ.size()
	# Gefängnis: kommt jetzt komplett aus knast_lib (Bake setzt es); hier nur die Fläche freihalten
	var kn=ORTE.knast[0]
	# Militärflugplatz: Kasernen, Hangars, Jets, Panzer, Radar, Tower
	var mi=ORTE.militaer[0];var hm=hs_welt(mi.x,mi.y-20)
	for k in 4:_platz_bei("fl_hangar",mi+Vector2(-500+k*90,-80),0.0,hm)
	for k in 3:_platz_bei("nd_kaserne",mi+Vector2(200+k*60,-120),0.0,hm)
	for k in 6:_platz_bei("nd_jet",mi+Vector2(-480+k*45,-20),0.0,hm)
	for k in 5:_platz_bei("nd_panzer",mi+Vector2(220+k*14,-40),0.0,hm)
	_platz_bei("nd_radar",mi+Vector2(450,-110),0.0,hm);_platz_bei("fl_tower",mi+Vector2(-100,-110),0.0,hm)
	for k in 3:_platz_bei("nd_heliplatz",mi+Vector2(-40+k*45,40),0.0,hm)
	_platz_bei("nd_tanklager",mi+Vector2(380,40),0.0,hm)
	for k in 3:_platz_bei("nd_container_reihe",mi+Vector2(150+k*0,60+k*14),0.0,hm)
	for k in 3:_platz_bei("nd_kaserne",mi+Vector2(200+k*60,-180),0.0,hm)
	for k in 4:_platz_bei("nd_panzer",mi+Vector2(220+k*14,-10),0.0,hm)
	# Wüstenflugplatz: Hangar, Wracks, Wellblechhütten
	var wf=ORTE.wflug[0];var hw=hs_welt(wf.x,wf.y)
	_platz_bei("fl_hangar",wf+Vector2(-150,-60),0.0,hw);_platz_bei("nd_huette",wf+Vector2(-90,-50),0.0,hw);_platz_bei("nd_huette",wf+Vector2(-70,-52),0.3,hw)
	_platz_bei("nd_wrackflieger",wf+Vector2(80,-70),0.4,hw);_platz_bei("nd_wrackflieger",wf+Vector2(200,-65),-0.5,hw)
	_platz_bei("fl_tower",wf+Vector2(-220,-50),0.0,hw)
	# Staubwinkel: Wasserturm
	var rd=ORTE.redneck[0];_platz_bei("nd_wasserturm",rd+Vector2(30,40),0.0)
	# Wüste: Kakteen und Felsen auf Sandflächen (nicht an Straßen, nicht in Orten)
	var nd=0
	for versuch in 9000:
		var w=Vector2(rng.randf_range(-3800,4200),rng.randf_range(-10600,-3200))
		var i=_ix(w.x);var k=_kz(w.y)
		if i<1 or k<1 or i>=GNX-1 or k>=GNZ-1:continue
		var j=(k*GNX+i)*4
		var sand=G0._bo[j+2];var trocken=G0._bo[j+3] if false else 0
		if sand<120 or NAT[k*GNX+i]<2.0:continue
		if frei(w-C)<12.0 or _belegt(w-C) or STADT[k*GNX+i]==1:continue
		var kit=("nd_kaktus_%d" if rng.randf()<0.6 else "nd_fels_%d")%rng.randi_range(0,2)
		var kk=K.KITS[kit];var aussen=Vector2(sin(rng.randf()*TAU),cos(rng.randf()*TAU))
		var F=w-C;var n=-aussen;var xf=Transform3D(Basis(Vector3.UP.cross(Vector3(aussen.x,0,aussen.y)),Vector3.UP,Vector3(aussen.x,0,aussen.y)),Vector3(F.x,ny(F)-0.2,F.y))
		PLATZ.append([kit,xf]);_occ(F);nd+=1
	print("NORD Sonderorte ",PLATZ.size()-n0," davon Wüste ",nd)

# ---------------- Landschaft zwischen den Orten ----------------
func h_end(w:Vector2)->float:   # endgültige Geländehöhe (Welt) nach gelaende_ziel
	var fx=(w.x-GX0)/MST;var fz=(w.y-GZ0)/MST;var i=clamp(int(floor(fx)),0,GNX-2);var k=clamp(int(floor(fz)),0,GNZ-2)
	var tx=clamp(fx-i,0.0,1.0);var tz=clamp(fz-k,0.0,1.0)
	var v=[]
	for jj in [k*GNX+i,k*GNX+i+1,(k+1)*GNX+i,(k+1)*GNX+i+1]:v.append(TH[jj] if not is_nan(TH[jj]) else NAT[jj])
	return lerp(lerp(v[0],v[1],tx),lerp(v[2],v[3],tx),tz)
func _land_ok(w:Vector2,rand:float)->int:   # 0 = nein, 1 = freie Landschaft, 2 = Ortsrand/Stadtgrün
	var i=_ix(w.x);var k=_kz(w.y)
	if i<1 or k<1 or i>=GNX-1 or k>=GNZ-1:return 0
	var j=k*GNX+i
	if WASSER[j]==1 or NAT[j]<2.5 or NAT[j]>600.0:return 0
	if AUSW_W.size.x>0 and AUSW_W.grow(260.0).has_point(w):return 0
	for o in ORTE:
		if o!="farm" and o!="redneck" and w.distance_to(ORTE[o][0])<ORTE[o][1]+40.0:return 0
	var F=w-C
	if SUED_RW.has_point(w):
		if SU==null:return 0
		if SU.dm_welt(w.x,w.y)<70.0 or SU.frei(F)<rand or SU._belegt(F):return 0
		return 1
	if frei(F)<rand or _belegt(F):return 0
	if MASKE[j]==1 or STADT[j]==1:return 2
	return 1
func _boden_art(w:Vector2)->Array:   # Gewichte [gras, wald, sand, fels, trocken]
	var i=_ix(w.x);var k=_kz(w.y);var j=(k*GNX+i)*4;var bo=G0._bo
	var a=[bo[j]/255.0,bo[j+1]/255.0,bo[j+2]/255.0,bo[j+3]/255.0]
	a.append(max(0.0,1.0-a[0]-a[1]-a[2]-a[3]))
	return a
var _orte_n:={}
func landschaft_orte():
	# besondere Plätze in der freien Landschaft (vor dem Gelände-Ziel: bekommen eine ebene Fläche)
	var t0=Time.get_ticks_msec();var n0=PLATZ.size()
	var plan=[["ld_schrott",7,14.0,45.0,"egal"],["ld_hochstand",50,18.0,1e9,"waldrand"],["ld_camp",12,30.0,1e9,"gruen"],["ld_holz",30,9.0,60.0,"wald"],
		["nd_huette",22,15.0,120.0,"gruen"],["nd_trailer_%d",10,12.0,50.0,"trocken"]]
	for e in plan:
		var kit:String=e[0];var soll:int=e[1];var gesetzt=0
		for versuch in 6000:
			if gesetzt>=soll:break
			var w=Vector2(rng.randf_range(-4300,4600),rng.randf_range(-11200,3400))
			if _land_ok(w,e[2])!=1:continue
			var fr=frei(w-C) if not SUED_RW.has_point(w) else SU.frei(w-C)
			if fr>e[3]:continue
			var b=_boden_art(w)
			match e[4]:
				"waldrand":if b[1]<0.25 or b[1]>0.8:continue
				"wald":if b[1]<0.4:continue
				"gruen":if b[0]+b[1]<0.5:continue
				"trocken":if b[2]+b[4]<0.4:continue
			# nicht zu steil
			var hm=G0._nat(w.x,w.y);var steil=false
			for d in [Vector2(12,0),Vector2(-12,0),Vector2(0,12),Vector2(0,-12)]:
				if abs(G0._nat(w.x+d.x,w.y+d.y)-hm)>3.0:steil=true
			if steil:continue
			var name=kit%rng.randi_range(0,5) if "%d" in kit else kit
			var yaw=rng.randf()*TAU
			# Zufahrt zur Straße ausrichten
			var ns=naechst(w-C) if not SUED_RW.has_point(w) else SU.naechst(w-C)
			if ns[2]>=0:var zu:Vector2=(ns[0]+C)-w;yaw=atan2(zu.x,zu.y)
			var n_vor=PLATZ.size()
			_platz_bei(name,w,yaw,hm)
			if PLATZ.size()>n_vor:gesetzt+=1
		_orte_n[kit]=gesetzt
	print("LANDSCHAFT Plätze ",PLATZ.size()-n0," ",_orte_n," ",Time.get_ticks_msec()-t0," ms")
func landschaft_natur():
	# Bäume, Gras, Steine, Büsche über die ganze Insel (nach dem Gelände-Ziel, auf der endgültigen Höhe)
	var t0=Time.get_ticks_msec();var n0=PLATZ.size();var nb=0
	var busch=KITLISTE.get("ghetto/busch",["busch_0"])
	var x=-4300.0
	while x<4600.0:
		var z=-11200.0
		while z<3400.0:
			var w=Vector2(x+rng.randf_range(-4.5,4.5),z+rng.randf_range(-4.5,4.5))
			z+=10.0
			var art=_land_ok(w,7.0)
			if art==0:continue
			var b=_boden_art(w);var r=rng.randf();var kit=""
			if art==2:
				if r<0.035:kit="ld_laub_%d"%rng.randi_range(0,2)
				elif r<0.06:kit=busch[rng.randi()%busch.size()]
			elif b[1]>=0.45:
				if r<0.5:kit=("ld_nadel_%d" if rng.randf()<0.55 else "ld_laub_%d")%rng.randi_range(0,2)
				elif r<0.62:kit="ld_gras_%d"%rng.randi_range(0,1)
				elif r<0.64:kit="ld_stein_%d"%rng.randi_range(0,2)
			elif b[3]>=0.4:
				if r<0.12:kit="ld_stein_%d"%rng.randi_range(0,2)
				elif r<0.18:kit="ld_nadel_%d"%rng.randi_range(0,2)
				elif r<0.26:kit="ld_gras_2"
			elif b[2]>=0.5:
				if r<0.01:kit="ld_stein_%d"%rng.randi_range(0,2)
			elif b[0]>=b[4]:
				if r<0.07:kit=("ld_laub_%d" if rng.randf()<0.8 else "ld_nadel_%d")%rng.randi_range(0,3 if rng.randf()<0.2 else 2)
				elif r<0.35:kit="ld_gras_%d"%rng.randi_range(0,1)
				elif r<0.38:kit=busch[rng.randi()%busch.size()]
				elif r<0.4:kit="ld_stein_%d"%rng.randi_range(0,2)
			else:
				if r<0.2:kit="ld_gras_2"
				elif r<0.24:kit="ld_stein_%d"%rng.randi_range(0,1)
				elif r<0.27:kit=busch[rng.randi()%busch.size()]
				elif r<0.29:kit="ld_laub_3"
			if kit=="" or not K.KITS.has(kit):continue
			var F=w-C;var sc=rng.randf_range(0.8,1.3)
			var xf=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(sc,sc,sc)),Vector3(F.x,h_end(w)-H0-0.12,F.y))
			PLATZ.append([kit,xf])
			if kit.begins_with("ld_laub") or kit.begins_with("ld_nadel"):
				nb+=1
				PLATZ.append(["ld_fern_nadel" if kit.begins_with("ld_nadel") else "ld_fern_laub",xf])
			if art==2:_occ(F)
		x+=10.0
	print("LANDSCHAFT Natur ",PLATZ.size()-n0," Bäume ",nb," ",Time.get_ticks_msec()-t0," ms")

# ---------------- Geometrie mit Höhe ----------------
var _belag_m:={}
func belag_mat(art:String)->Material:
	# Schotter/Sandweg: kleine Kachel-Textur, extern gespeichert (alle Kacheln teilen sie)
	if _belag_m.has(art):return _belag_m[art]
	var pfad="res://assets/cache/comic/kits/belag_%s.res"%art
	var N=128;var img=Image.create(N,N,false,Image.FORMAT_RGB8);var r=RandomNumberGenerator.new();r.seed=art.hash()
	for y in N:
		for x in N:
			var c=Color(0.56,0.51,0.45)*(0.85+r.randf()*0.25) if art=="schotter" else Color(0.78,0.67,0.48)*(0.92+r.randf()*0.12)
			c.a=1.0;img.set_pixel(x,y,c)
	if art=="schotter":
		for k in 380:
			var q=Vector2i(r.randi()%N,r.randi()%N);var g=r.randf_range(0.35,0.78)
			for dy in 2:
				for dx in 2:img.set_pixel((q.x+dx)%N,(q.y+dy)%N,Color(g,g*0.96,g*0.9))
	img.generate_mipmaps()
	var m=StandardMaterial3D.new();m.albedo_texture=ImageTexture.create_from_image(img);m.uv1_triplanar=true;m.uv1_world_triplanar=true;m.uv1_scale=Vector3(0.35,0.35,0.35)
	m.diffuse_mode=BaseMaterial3D.DIFFUSE_TOON;m.roughness=1.0;m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ResourceSaver.save(m,pfad);m=load(pfad)
	_belag_m[art]=m;L.kein_schatten[m]=true
	return m
func _gelegt_bei(g:Dictionary,q:PackedVector2Array)->Array:
	var bb=Rect2(q[0],Vector2.ZERO)
	for v in q:bb=bb.expand(v)
	var out=[];var ges={}
	for x in range(int(floor(bb.position.x/20.0)),int(floor(bb.end.x/20.0))+1):
		for z in range(int(floor(bb.position.y/20.0)),int(floor(bb.end.y/20.0))+1):
			for e in g.get(Vector2i(x,z),[]):
				if ges.has(e[2]):continue
				ges[e[2]]=true
				if e[1].intersects(bb.grow(-0.001)) and not Geometry2D.intersect_polygons(q,e[0]).is_empty():out.append(e[0])
	return out
var _gelegt_n:=0
var GW:={}   # schon gelegte Gehwegflächen (20-m-Zellen)
var _letzt_fremd:=[]
const GW_DBG:=[Vector2(1630.43,-7491.32),Vector2(-1598.89,-9272.53),Vector2(1063.86,-6063.33)]   # Diagnose: Gehweg fehlt dort
# Dreieck legen, aber nur dort, wo noch keine Fläche derselben Art liegt (Höhe aus der Ebene des Dreiecks)
func _tri_frei(so,A:Vector3,B:Vector3,C:Vector3,g:Dictionary):
	var q=PackedVector2Array([Vector2(A.x,A.z),Vector2(B.x,B.z),Vector2(C.x,C.z)])
	var d=(B.z-C.z)*(A.x-C.x)+(C.x-B.x)*(A.z-C.z)
	if abs(d)<1e-6:return
	var fremd=_gelegt_bei(g,q)
	_letzt_fremd=fremd
	_gelegt_dazu(g,q)
	if fremd.is_empty():L._tri(so,A,B,C,Vector3.UP);return
	if Geometry2D.is_polygon_clockwise(q):q.reverse()
	var teile=[q]
	for f in fremd:
		var t2=[]
		for t in teile:
			for y in L.ausschneiden(t,f):
				if not Geometry2D.is_polygon_clockwise(y) and y.size()>=3:t2.append(y)
		teile=t2
	var hy=func(p:Vector2)->float:
		var l1=((B.z-C.z)*(p.x-C.x)+(C.x-B.x)*(p.y-C.z))/d
		var l2=((C.z-A.z)*(p.x-C.x)+(A.x-C.x)*(p.y-C.z))/d
		return l1*A.y+l2*B.y+(1.0-l1-l2)*C.y
	for t in teile:
		var idx=L.dreiecke(t)
		for k in range(0,idx.size(),3):
			var a:Vector2=t[idx[k]];var b:Vector2=t[idx[k+1]];var c:Vector2=t[idx[k+2]]
			L._tri(so,Vector3(a.x,hy.call(a),a.y),Vector3(b.x,hy.call(b),b.y),Vector3(c.x,hy.call(c),c.y),Vector3.UP)
func _ohne_gehwegband(um:PackedVector2Array)->Array:
	var bb=Rect2(um[0],Vector2.ZERO)
	for v in um:bb=bb.expand(v)
	var teile=[um];var gesehen={}
	for x in range(int(floor(bb.position.x/20.0))-1,int(floor(bb.end.x/20.0))+2):
		for z in range(int(floor(bb.position.y/20.0))-1,int(floor(bb.end.y/20.0))+2):
			for sg in SEG.get(Vector2i(x,z),[]):
				if gesehen.has(sg):continue
				gesehen[sg]=true
				var r=ROADS[sg.x]
				if not r.stadt or float(r.sw)<=0.0:continue
				var P:PackedVector2Array=r.P;var j=sg.y
				if j+1>=P.size():continue
				var d=(P[j+1]-P[j]).normalized();var nn=Vector2(-d.y,d.x)*(r.w+float(r.sw)+0.05)
				var f=PackedVector2Array([P[j]-d*0.5+nn,P[j+1]+d*0.5+nn,P[j+1]+d*0.5-nn,P[j]-d*0.5-nn])
				if Geometry2D.is_polygon_clockwise(f):f.reverse()
				var t2=[]
				for t in teile:
					for y in L.ausschneiden(t,f):
						if not Geometry2D.is_polygon_clockwise(y) and y.size()>=3:t2.append(y)
				teile=t2
	return teile
func _gelegt_dazu(g:Dictionary,q:PackedVector2Array):
	var bb=Rect2(q[0],Vector2.ZERO)
	for v in q:bb=bb.expand(v)
	_gelegt_n+=1;var e=[q,bb,_gelegt_n]
	for x in range(int(floor(bb.position.x/20.0)),int(floor(bb.end.x/20.0))+1):
		for z in range(int(floor(bb.position.y/20.0)),int(floor(bb.end.y/20.0))+1):
			var k=Vector2i(x,z)
			if not g.has(k):g[k]=[]
			g[k].append(e)
# Kreuzungsplatte: jeder Knoten bekommt EINE Höhe (die der vorrangigen Straße an der Knotenmitte). Alle Arme
# liegen im Knotenkreis (Gehweg-Schnittradius) genau auf dieser Höhe und laufen danach über 12 m (smoothstep)
# in ihr eigenes Profil zurück. Weil Fahrbahn, Gehweg, Ecken und Markierung alle aus r.Y entstehen, passen sie
# an der Einmündung zusammen – keine Keile, Stufen oder schrägen Querschnitte mehr.
const PLATTE_AUSLAUF=12.0
var _plateau_fertig:=false
func _knoten_plateau():
	if _plateau_fertig:return
	_plateau_fertig=true
	var knoten={}   # gerundete Mitte -> [Mitte, Radius, [Straßen]]
	for j in JUNC:
		var c:Vector2=j.p;var k=Vector2i(roundi(c.x*2.0),roundi(c.y*2.0))
		if not knoten.has(k):knoten[k]=[c,0.0,[]]
		knoten[k][1]=max(knoten[k][1],float(j.r)+3.0)
		for ri in [j.a,j.b]:
			if ri>=0 and ri<ROADS.size() and ROADS[ri].has("Y") and not ri in knoten[k][2]:knoten[k][2].append(ri)
	var n=0
	for k in knoten:
		var c:Vector2=knoten[k][0];var R:float=knoten[k][1];var arme:Array=knoten[k][2]
		if arme.size()<2:continue
		# Brücken/Unterführungen: Arme, die an der Mitte mehr als 1,5 m auseinanderliegen, sind kein Knoten
		var hoch=arme[0]
		for ri in arme:
			if _vor(ri,hoch):hoch=ri
		var yj=_y_mitte(ROADS[hoch],c)
		for ri in arme:
			var r=ROADS[ri];var Y:PackedFloat32Array=r.Y;var P:PackedVector2Array=r.P
			if abs(_y_mitte(r,c)-yj)>1.5:continue
			for i in P.size():
				var d=P[i].distance_to(c)
				if d>R+PLATTE_AUSLAUF:continue
				Y[i]=lerp(yj,Y[i],smoothstep(R,R+PLATTE_AUSLAUF,d))
			r["Y"]=Y;n+=1
	print("NORD Kreuzungsplatten ",knoten.size()," Arme angeglichen ",n)
func _y_mitte(r,c:Vector2)->float:
	var P:PackedVector2Array=r.P;var Y:PackedFloat32Array=r.Y;var best=1e9;var y=0.0
	for i in P.size()-1:
		var a:Vector2=P[i];var b:Vector2=P[i+1]
		var t=clamp((c-a).dot(b-a)/max((b-a).length_squared(),0.0001),0.0,1.0)
		var d=c.distance_to(a.lerp(b,t))
		if d<best:best=d;y=lerp(Y[i],Y[i+1],t)
	return y
func fahrbahnen():
	_knoten_plateau()
	var flick=T(Color(0.2,0.2,0.22));var gelb=T(Color(0.95,0.8,0.15))
	var bank=T(Color(0.47,0.6,0.33)).duplicate();var bank_sand=T(Color(0.72,0.62,0.45)).duplicate();bank.resource_name="bankett";bank_sand.resource_name="bankett_sand";L.kein_schatten[bank_sand]=true;L.kein_schatten[bank]=true;L.kein_schatten[L.M.asphalt]=true;L.kein_schatten[L.M.markierung]=true;L.kein_schatten[gelb]=true;L.kein_schatten[L.M.pflaster]=true
	var alt=L.koll_an;L.koll_an=true
	# Reihenfolge nach Vorfahrt: vorrangige Straßen zuerst; jede spätere Fläche spart alles aus, was schon
	# liegt (auch eigene Stücke an engen Kurven) -> nirgends zwei Fahrbahnen übereinander
	var folge=range(ROADS.size());folge.sort_custom(func(a,b):return _vor(a,b))
	var gelegt={}   # 20-m-Zelle -> [Vierecke]
	FB_GELEGT=gelegt
	for ri in folge:
		var r=ROADS[ri];var belag=r.get("belag","asphalt")
		var so=L._st(L.M.asphalt if belag=="asphalt" else belag_mat(belag),true)
		var P:PackedVector2Array=r.P;var Y:PackedFloat32Array=r.Y;var n=P.size()
		var Ls=[];var Rs=[];var La=[];var Ra=[]
		for i in n:
			var d:Vector2=(P[min(i+1,n-1)]-P[max(i-1,0)]).normalized();var nn=Vector2(-d.y,d.x)
			var e=0.0
			if i==0 or i==n-1:
				e=r.w*0.6
				# Einmündung in eine vorrangige Straße: weiter hineinziehen (wird an deren Belag abgeschnitten),
				# sonst bleibt bei schrägem Winkel ein Keil Gelände zwischen den Fahrbahnen frei
				var ne=naechst(P[i],ri)
				if ne[2]>=0 and ne[3]<ROADS[ne[2]].w+r.w and _vor(ne[2],ri):e=clamp(ne[3],r.w*0.6,r.w*1.8)   # bis zur Mittellinie der anderen, nicht darüber hinaus
			var pp=P[i]+(d*(-e if i==0 else e))
			var a3=Vector3(pp.x+nn.x*r.w,Y[i]+0.06,pp.y+nn.y*r.w);var b3=Vector3(pp.x-nn.x*r.w,Y[i]+0.06,pp.y-nn.y*r.w)
			# auf einer vorrangigen Fahrbahn immer knapp unter deren Belag (kein Durchstechen an Einmündungen)
			La.append(a3.y);Ra.append(b3.y)
			a3.y=_y_an(a3,ri);b3.y=_y_an(b3,ri)
			# enge Kurve: die Innenkante liefe rückwärts (Viereck überschlägt sich -> doppelte Fläche) -> dort festhalten
			if i>0:
				# ganz festhalten (auch Höhe): sonst stünden zwei Höhen übereinander -> senkrechte Kante/steiles Dreieck
				if Vector2(a3.x-Ls[i-1].x,a3.z-Ls[i-1].z).dot(d)<0.0:a3=Ls[i-1]
				if Vector2(b3.x-Rs[i-1].x,b3.z-Rs[i-1].z).dot(d)<0.0:b3=Rs[i-1]
			Ls.append(a3);Rs.append(b3)
		# an Einmündungen angehobene/abgesenkte Ecken über 6 m auslaufen (innerhalb des Kreuzungskreises, Gehwege unberührt) lassen (kein Knick/Hubbel an der Kante)
		for S in [[Ls,La],[Rs,Ra]]:
			var A:Array=S[0];var A0:Array=S[1];var korr=[]
			for j in n:korr.append(0.0)
			for ende in [0,n-1]:
				var dl=A[ende].y-A0[ende]
				if abs(dl)<0.005:continue
				var st=1 if ende==0 else -1;var j=ende+st;var lg=0.0
				while j>=0 and j<n:
					lg+=Vector2(A[j].x-A[j-st].x,A[j].z-A[j-st].z).length()
					if lg>=6.0:break
					if abs(A[j].y-A0[j])<0.001:korr[j]+=dl*(1.0-lg/6.0)
					j+=st
			for j in n:A[j].y+=korr[j]
		for i in n-1:
			# an Einmündungen: das Stück unter einer vorrangigen Straße weglassen (keine doppelte Fläche)
			var q=PackedVector2Array([Vector2(Ls[i].x,Ls[i].z),Vector2(Ls[i+1].x,Ls[i+1].z),Vector2(Rs[i+1].x,Rs[i+1].z),Vector2(Rs[i].x,Rs[i].z)])
			if Geometry2D.is_polygon_clockwise(q):q.reverse()
			var fremd=_gelegt_bei(gelegt,q)
			_gelegt_dazu(gelegt,q)
			if fremd.is_empty():
				L._tri(so,Ls[i],Ls[i+1],Rs[i+1],Vector3.UP);L._tri(so,Ls[i],Rs[i+1],Rs[i],Vector3.UP)
				continue
			var teile=[q]
			for f in fremd:
				var t2=[]
				for t in teile:
					for y in L.ausschneiden(t,f):
						if not Geometry2D.is_polygon_clockwise(y) and y.size()>=3:t2.append(y)
				teile=t2
			for t in teile:
				var idx=L.dreiecke(t)
				for k in range(0,idx.size(),3):
					var V=[]
					for m in 3:
						var pv:Vector2=t[idx[k+m]]
						var a=P[i];var b=P[i+1]
						var tt=clamp((pv-a).dot(b-a)/max((b-a).length_squared(),0.0001),0.0,1.0)
						var yv=lerp(Y[i],Y[i+1],tt)+0.06
						V.append(Vector3(pv.x,_y_an(Vector3(pv.x,yv,pv.y),ri),pv.y))
					L._tri(so,V[0],V[1],V[2],Vector3.UP)
		# Bankett: schräg vom Fahrbahnrand 2,6 m nach außen ins Gelände (statt senkrechter Kante)
		if not r.stadt:
			# Bankett in der Farbe der Umgebung (Wüste: Sand/Schotter statt grünem Streifen)
			var ba=_boden_art(r.P[n/2]+C)
			var sb=L._st(bank_sand if ba[2]+ba[4]>0.5 else bank,true)
			for i in n-1:
				for sd in [1,-1]:
					var a=Ls[i] if sd>0 else Rs[i];var b=Ls[i+1] if sd>0 else Rs[i+1]
					var o=(a-(Rs[i] if sd>0 else Ls[i]));o.y=0;o=o.normalized()
					var o2=(b-(Rs[i+1] if sd>0 else Ls[i+1]));o2.y=0;o2=o2.normalized()
					var mid=(a+b)*0.5+o*1.3
					if auf_fahrbahn(Vector2(mid.x,mid.z),ri,0.5):continue
					var a_in=a-o*0.05-Vector3(0,0.03,0);var b_in=b-o2*0.05-Vector3(0,0.03,0)
					var a_out=a+o*2.6-Vector3(0,0.41,0);var b_out=b+o2*2.6-Vector3(0,0.41,0)
					if sd>0:L._tri(sb,a_in,a_out,b_out,Vector3.UP);L._tri(sb,a_in,b_out,b_in,Vector3.UP)
					else:L._tri(sb,a_in,b_in,b_out,Vector3.UP);L._tri(sb,a_in,b_out,a_out,Vector3.UP)
	# Schürze: senkrechte Erd-/Mauerkante 6 m nach unten am äußeren Rand (Gehweg bzw. Bankett). Liegt das
	# Gelände tiefer, sieht man eine Böschungsmauer statt eines Spalts – und niemand fährt unter die Straße.
	var sch:StandardMaterial3D=T(Color(0.5,0.46,0.4)).duplicate();sch.cull_mode=BaseMaterial3D.CULL_DISABLED   # Schürze/Böschungsmauer: auch von der Hangseite sichtbar
	SCHUERZE_MAT=sch
	for ri in ROADS.size():
		var r=ROADS[ri];var P:PackedVector2Array=r.P;var Y:PackedFloat32Array=r.Y;var n=P.size()
		var aus=r.w+(r.sw if r.stadt else 2.6);var oben=0.11 if r.stadt else -0.35
		var ss=L._st(sch,true)
		for i in n-1:
			var d:Vector2=(P[i+1]-P[i]).normalized();var nn=Vector2(-d.y,d.x)
			var ta=_vt(P,i);var tb=_vt(P,i+1)
			var na=Vector2(-ta.y,ta.x);var nb=Vector2(-tb.y,tb.x)
			for sd in [1,-1]:
				var a=P[i]+na*aus*sd;var b=P[i+1]+nb*aus*sd
				var mid=(a+b)*0.5
				if auf_fahrbahn(mid,ri,0.8) or nah_kreuzung(mid,2.0):continue
				var ya=Y[i]+oben;var yb=Y[i+1]+oben
				var A=Vector3(a.x,ya,a.y);var B=Vector3(b.x,yb,b.y);var A2=Vector3(a.x,ya-14.0,a.y);var B2=Vector3(b.x,yb-14.0,b.y)
				var nrm=Vector3(nn.x*sd,0,nn.y*sd)
				# beidseitig: von unten/hinten gesehen keine unsichtbare Rückseite
				L._tri(ss,A,A2,B2,nrm);L._tri(ss,A,B2,B,nrm);L._tri(ss,A,B2,A2,-nrm);L._tri(ss,A,B,B2,-nrm)
	L.koll_an=alt
	for ri in ROADS.size():
		var r=ROADS[ri];var s=4.0;var Lg:float=r.S[-1]
		if r.get("belag","asphalt")!="asphalt":continue
		while s<Lg-4.0:
			var b=bei(r,s);var p:Vector2=b[0];var t:Vector2=b[1];var nn=Vector2(-t.y,t.x)
			# 3 cm über dem tatsächlichen Belag (an Einmündungen angeglichen), nie gleichauf mit Asphalt
			var y=max(y_bei(r,s)+0.09,_y_an(Vector3(p.x,y_bei(r,s)+0.06,p.y),ri)+0.03)
			# Strich folgt der Steigung: flach liegend tauchte ein 3-m-Strich am Hang an einem Ende in den Asphalt
			# (doppelte Fläche gelb/Asphalt). Enden je 3 cm über ihrem Belag.
			var pa=bei(r,max(s-1.5,0.0))[0];var pb=bei(r,min(s+1.5,Lg))[0]
			var ya=max(y_bei(r,max(s-1.5,0.0))+0.09,_y_an(Vector3(pa.x,y_bei(r,max(s-1.5,0.0))+0.06,pa.y),ri)+0.03)
			var yb=max(y_bei(r,min(s+1.5,Lg))+0.09,_y_an(Vector3(pb.x,y_bei(r,min(s+1.5,Lg))+0.06,pb.y),ri)+0.03)
			y=max(y,(ya+yb)*0.5)
			var bas=Basis(Vector3.UP,atan2(t.x,t.y))*Basis(Vector3.RIGHT,-atan2(yb-ya,3.0))
			# Markierung, die auf eine andere Fahrbahn reicht (Einmündung/Überlappung), läge 1 cm auf deren Belag
			if auf_fahrbahn(p,ri,1.6 if r.orig!="autobahn" else 0.6):s+=3.0;continue
			if nah_kreuzung(p,3.0):s+=3.0;continue   # in der Kreuzungsplatte keine Linien
			if r.orig=="autobahn":
				if fmod(s,12.0)<4.0:
					for o in [-r.w*0.5,r.w*0.5]:var q=p+nn*o;L.box(L.M.markierung,Vector3(q.x,y,q.y),Vector3(0.18,0.012,4.0),bas,0.0)
				for o in [-0.25,0.25]:var q=p+nn*o;L.box(gelb,Vector3(q.x,y,q.y),Vector3(0.15,0.012,2.95),bas,0.0)
				if fmod(s,6.0)<3.0:
					for o in [-r.w-0.6,r.w+0.6]:
						var q=p+nn*o;L.box(L.M.metall,Vector3(q.x,y+0.55,q.y),Vector3(0.08,0.3,3.1),bas,0.0)
						L.box(L.M.metall,Vector3(q.x,y+0.3,q.y),Vector3(0.1,0.6,0.1),bas,0.0)
			elif r.typ!="gasse" and fmod(s,9.0)<3.0 and not nah_kreuzung(p,2.0):
				L.box(L.M.markierung if r.stadt else gelb,Vector3(p.x,y,p.y),Vector3(0.14,0.012,2.6),bas,0.0)
			pass
			s+=3.0
	# Rollbahnen
	var so2=L._st(L.M.asphalt,true)
	for sd in SONDER:
		var P:PackedVector2Array=sd.P;var n=P.size()
		var mat_sand=stil(P[n/2])=="wflug"
		var so3=L._st(T(Color(0.72,0.62,0.45)),true) if mat_sand else so2
		for i in n-1:
			var a:Vector2=P[i];var b:Vector2=P[i+1];var t=(b-a).normalized();var nn=Vector2(-t.y,t.x)
			var ya=hy(a)+0.08;var yb=hy(b)+0.08
			var A1=Vector3(a.x+nn.x*sd.w,ya,a.y+nn.y*sd.w);var A2=Vector3(a.x-nn.x*sd.w,ya,a.y-nn.y*sd.w)
			var B1=Vector3(b.x+nn.x*sd.w,yb,b.y+nn.y*sd.w);var B2=Vector3(b.x-nn.x*sd.w,yb,b.y-nn.y*sd.w)
			L._tri(so3,A1,B1,B2,Vector3.UP);L._tri(so3,A1,B2,A2,Vector3.UP)
			if sd.typ=="runway" and i%3==0 and not mat_sand:L.box(L.M.markierung,Vector3(a.x,ya+0.01,a.y),Vector3(0.6,0.01,6.0),Basis(Vector3.UP,atan2(t.x,t.y)),0.0)
# Richtung an einem Straßenpunkt (Mittel aus beiden Nachbarsegmenten) – gemeinsame Kanten ohne Knick
func _vt(P:PackedVector2Array,i:int)->Vector2:
	var a=P[max(i-1,0)];var b=P[min(i+1,P.size()-1)]
	return (b-a).normalized()
# Wendehammer statt stumpfem Ende: runde Asphaltfläche (r = w+3, mind. 8 m) mit umlaufendem Gehweg und Bordstein.
# Nur wenn rundum Platz ist (kein Grundstück, keine andere Straße); sonst bleibt die U-Form.
var WENDE:=[]   # [Mitte (lokal), Innenradius Gehweg, Außenradius, Gehweghöhe (lokal)] – für das Bankett im Bake
func _wendehammer(ri:int,p0:Vector2,d:Vector2,y0:float,so,sk)->bool:
	var r=ROADS[ri];var w=float(r.w);var sw=float(r.sw)
	var R=max(w+3.0,8.0);var c=p0+d*(R-w*0.5);var RA=R+sw
	for k in 24:
		var u=Vector2(cos(k*TAU/24.0),sin(k*TAU/24.0))
		for rr in [R*0.5,R,RA+1.5]:
			var q=c+u*rr
			if (q-p0).dot(d)<0.5:continue
			if _belegt(q) or auf_fahrbahn(q,ri,0.5):return false
			if rr>R and _im_gehwegband(q) and (q-p0).dot(d)>sw+1.0:return false
	var yf=y0+0.06;var ys=y0+0.11
	var sa=L._st(L.M.asphalt if r.get("belag","asphalt")=="asphalt" else belag_mat(r.belag),true)
	var N=28
	for k in N:
		var u0=Vector2(cos(k*TAU/N),sin(k*TAU/N));var u1=Vector2(cos((k+1)*TAU/N),sin((k+1)*TAU/N))
		_tri_frei(sa,Vector3(c.x,yf,c.y),Vector3(c.x+u1.x*R,yf,c.y+u1.y*R),Vector3(c.x+u0.x*R,yf,c.y+u0.y*R),FB_GELEGT)
	for k in N:
		var u0=Vector2(cos(k*TAU/N),sin(k*TAU/N));var u1=Vector2(cos((k+1)*TAU/N),sin((k+1)*TAU/N))
		var a0=c+u0*R;var a1=c+u1*R;var b0=c+u0*RA;var b1=c+u1*RA
		_tri_frei(so,Vector3(a0.x,ys,a0.y),Vector3(a1.x,ys,a1.y),Vector3(b1.x,ys,b1.y),GW)
		_tri_frei(so,Vector3(a0.x,ys,a0.y),Vector3(b1.x,ys,b1.y),Vector3(b0.x,ys,b0.y),GW)
		# Bordstein-Stirnseite zur Fahrbahn (nur jenseits des Straßenendes, sonst steht sie auf der Fahrbahn)
		if (a0-p0).dot(d)>0.3 and (a1-p0).dot(d)>0.3:
			var inn=Vector3(-(u0.x+u1.x),0,-(u0.y+u1.y)).normalized()
			L._tri(sk,Vector3(a0.x,ys,a0.y),Vector3(a1.x,ys,a1.y),Vector3(a1.x,yf-0.05,a1.y),inn)
			L._tri(sk,Vector3(a0.x,ys,a0.y),Vector3(a1.x,yf-0.05,a1.y),Vector3(a0.x,yf-0.05,a0.y),inn)
	WENDE.append([c,R,RA,ys])
	return true
# Sackgasse: Gehweg läuft um das Fahrbahnende herum (U-Form), mit Kante bis ins Gelände
func _sackgassen_enden(so,sk,jr:Dictionary)->int:
	var n_e=0
	for ri in ROADS.size():
		var r=ROADS[ri]
		if not r.stadt or r.sw<=0.0:continue
		var P:PackedVector2Array=r.P;var Y:PackedFloat32Array=r.Y;var n=P.size()
		if n<2:continue
		for e in [0,n-1]:
			var frei=true
			for kk in jr.get(ri,[]):
				if P[e].distance_to(kk[1])<kk[2]+r.w:frei=false;break
			if not frei:continue
			var d:Vector2=(P[0]-P[1]).normalized() if e==0 else (P[n-1]-P[n-2]).normalized()
			# keine echte Sackgasse, wenn dort eine andere Straße weiterläuft oder anschließt
			if auf_fahrbahn(P[e]+d*(r.w*0.6+1.0),ri,0.5) or auf_fahrbahn(P[e]+d*(r.w*0.6+r.sw*0.5),ri,0.5):continue
			var nn=Vector2(-d.y,d.x);var y=Y[e]+0.11;var ex=r.w*0.6;var w=r.w;var sw=r.sw
			if _wendehammer(ri,P[e],d,Y[e],so,sk):n_e+=1;continue
			var Q=func(a:Vector2,b:Vector2,c:Vector2,dd:Vector2):
				_tri_frei(so,Vector3(a.x,y,a.y),Vector3(b.x,y,b.y),Vector3(c.x,y,c.y),GW)
				_tri_frei(so,Vector3(a.x,y,a.y),Vector3(c.x,y,c.y),Vector3(dd.x,y,dd.y),GW)
			var p0=P[e]
			for sd in [1.0,-1.0]:
				Q.call(p0+nn*sd*w,p0+nn*sd*(w+sw),p0+nn*sd*(w+sw)+d*ex,p0+nn*sd*w+d*ex)
			Q.call(p0+d*ex-nn*(w+sw),p0+d*ex+nn*(w+sw),p0+d*(ex+sw)+nn*(w+sw),p0+d*(ex+sw)-nn*(w+sw))
			# Außenkante (drei Seiten) senkrecht ins Gelände
			var ecken=[p0+nn*(w+sw),p0+d*(ex+sw)+nn*(w+sw),p0+d*(ex+sw)-nn*(w+sw),p0-nn*(w+sw)]
			for i in 3:
				var A=ecken[i];var B=ecken[i+1];var t=(B-A).normalized();var o=Vector3(t.y,0,-t.x)
				if o.dot(Vector3(d.x,0,d.y))<0.0 and i==1:o=-o
				var mitte_ab=(A+B)*0.5-p0
				if Vector2(o.x,o.z).dot(mitte_ab)<0.0:o=-o
				L._tri(sk,Vector3(A.x,y,A.y),Vector3(B.x,y,B.y),Vector3(B.x,y-6.0,B.y),o)
				L._tri(sk,Vector3(A.x,y,A.y),Vector3(B.x,y-6.0,B.y),Vector3(A.x,y-6.0,A.y),o)
			n_e+=1
	print("NORD Sackgassen-Gehwege ",n_e)
	return n_e
func platten():
	# Gehwege: ein durchgehendes Band je Straßenseite (Punkt-Normalen, keine Sägezähne). An Kreuzungen wird das
	# Band genau auf dem Kreis R um den Knoten abgeschnitten; die Ecken zwischen den Armen schließen exakt an
	# diese Schnittkanten an (keine zwei Flächen übereinander, kein Spalt). Außenkante: Böschungsmauer.
	var alt=L.koll_an;L.koll_an=true
	var so=L._st(L.M.pflaster,true);var n_ok=0;var sk=L._st(L.M.stein,true)
	ENDEN={};GW={};GU={}
	# gelegte Fahrbahnflächen vorab: Gehwegstücke werden an ihnen abgeschnitten (kein Pflaster auf Asphalt)
	for zk in FB_GELEGT:GW[zk]=FB_GELEGT[zk].duplicate();GU[zk]=FB_GELEGT[zk].duplicate()
	# Grundstücke (große Bausätze) vorab als belegt eintragen: Gehwege/Ecken werden an deren Umriss abgeschnitten
	# statt 1 cm unter/über dem Rasen weiterzulaufen (doppelte Fläche)
	for pl in PLATZ:
		var kk=K.KITS.get(pl[0],null)
		if kk==null or kk.w<6.0:continue
		# Natur (Bäume, Fernwald, Felsen, Totholz) hat keine Bodenplatte: ihr Umriss schnitt sonst 1277-mal den Gehweg ab
		# (Rasen/Gelände ohne Gehweg und ohne Kollision 0,6 m unter der Straße)
		var kn=String(pl[0])
		if kn.begins_with("nt_") or kn.begins_with("ld_") or kn.begins_with("nd_fels") or kn.begins_with("nd_kaktus"):continue
		var xf:Transform3D=pl[1];var um=PackedVector2Array()
		for c in [Vector3(-kk.w*0.5,0,0),Vector3(kk.w*0.5,0,0),Vector3(kk.w*0.5,0,-kk.d),Vector3(-kk.w*0.5,0,-kk.d)]:
			var w=xf*c;um.append(Vector2(w.x,w.z))
		if Geometry2D.is_polygon_clockwise(um):um.reverse()
		# Diagnose: welche Bausätze ragen ins Gehwegband (schneiden dort den Gehweg ab)?
		for ci in 4:
			var pa:Vector2=um[ci];var pb:Vector2=um[(ci+1)%4];var drin=false
			for st in 9:
				if _im_gehwegband(pa.lerp(pb,st/8.0)):drin=true;break
			if drin:print("GW_IM_BAND ",pl[0]," bei ",(um[0]+um[2])*0.5+C);break
		_gelegt_dazu(GW,um)
		# Villen: Pflanztröge vor der Gartenmauer stehen auf dem Gehweg -> dort kein Pflaster darunter
		if String(pl[0]).begins_with("nd_villa_"):
			var vi=int(String(pl[0]).get_slice("_",2));var o0=5.0;var o1=15.0
			if vi%3==2:o0=-7.4;o1=9.2
			for seg in [[-15.0,o0],[o1,15.0]]:
				if seg[1]-seg[0]<0.6:continue
				var tr=PackedVector2Array()
				for c in [Vector3(seg[0],0,0.0),Vector3(seg[1],0,0.0),Vector3(seg[1],0,0.78),Vector3(seg[0],0,0.78)]:
					var w=xf*c;tr.append(Vector2(w.x,w.z))
				if Geometry2D.is_polygon_clockwise(tr):tr.reverse()
				_gelegt_dazu(GW,tr)
	var jr={}   # Straße -> [[Knotenindex, Mitte, R]]
	for ji in JUNC.size():
		var j=JUNC[ji]
		for ri in [j.a,j.b]:
			if not jr.has(ri):jr[ri]=[]
			# Andere Straße ohne Gehweg (Landstraße/Zufahrt): keine Ecke zu bauen -> Gehweg bis an deren Fahrbahn
			# führen (Rest schneidet _tri_frei an der gelegten Fahrbahn ab), statt 11 m vorher aufzuhören
			var ot=j.b if ri==j.a else j.a
			var R=float(j.r)+3.0
			if ot>=0 and ot<ROADS.size() and (not ROADS[ot].stadt or ROADS[ot].sw<=0.0):R=ROADS[ot].w+0.4
			jr[ri].append([ji,j.p,R])
	for ri in ROADS.size():
		var r=ROADS[ri]
		if not r.stadt or r.sw<=0.0:continue
		var P:PackedVector2Array=r.P;var Y:PackedFloat32Array=r.Y
		var knoten=jr.get(ri,[])
		for i in P.size()-1:
			var t1:Vector2=_vt(P,i);var t2:Vector2=_vt(P,i+1)
			var u0=0.0;var u1=1.0;var kn0=-1;var kn1=-1
			var weg=false
			for kk in knoten:
				var c:Vector2=kk[1];var R:float=kk[2]
				var in0=P[i].distance_to(c)<R;var in1=P[i+1].distance_to(c)<R
				if in0 and in1:weg=true;break
				if in0 or in1:
					var tt=_kreis_schnitt(P[i],P[i+1],c,R)
					if in0 and tt>u0:u0=tt;kn0=kk[0]
					if in1 and tt<u1:u1=tt;kn1=kk[0]
			if weg or u1-u0<0.02:continue
			var q0=P[i].lerp(P[i+1],u0);var q1=P[i].lerp(P[i+1],u1)
			var m0=t1.lerp(t2,u0).normalized();var m1=t1.lerp(t2,u1).normalized()
			var y0=lerp(Y[i],Y[i+1],u0)+0.11;var y1=lerp(Y[i],Y[i+1],u1)+0.11
			for sd in [1,-1]:
				var n0=Vector2(-m0.y,m0.x)*sd;var n1=Vector2(-m1.y,m1.x)*sd
				var a0:Vector2=q0+n0*r.w;var a1:Vector2=q0+n0*(r.w+r.sw);var c0:Vector2=q1+n1*r.w;var c1:Vector2=q1+n1*(r.w+r.sw)
				var mid=(a0+a1+c0+c1)*0.25
				if auf_fahrbahn(mid,ri,0.3):continue
				# Innenkante 0,5 m unter die Fahrbahn gezogen: _tri_frei schneidet sie exakt an der gelegten Fahrbahn
				# ab. Weicht deren Rand (Einmündungsangleich, enge Kurve) von r.w ab, bleibt so kein Rasenstreifen frei
				var ai:Vector2=q0+n0*(r.w-0.5);var ci:Vector2=q1+n1*(r.w-0.5)
				_tri_frei(so,Vector3(ai.x,y0,ai.y),Vector3(ci.x,y1,ci.y),Vector3(c1.x,y1,c1.y),GW)
				_tri_frei(so,Vector3(ai.x,y0,ai.y),Vector3(c1.x,y1,c1.y),Vector3(a1.x,y0,a1.y),GW)
				for dp in GW_DBG:
					if (a1+C).distance_to(dp)<9.0 or (c1+C).distance_to(dp)<9.0:
						var fr=[]
						for f in _letzt_fremd:
							fr.append(Array(f).slice(0,4).map(func(v):return v+C))
						print("GW_DBG ",dp," Str ",ri," i ",i," a1 ",a1+C," c1 ",c1+C," w ",r.w," sw ",r.sw," fremd ",fr.size()," ",fr)
				# Außenkante bis ins Gelände nur dort, wo die Straßen-Schürze fehlt (nahe Kreuzungen) – sonst doppelte Wand
				var mo=(a1+c1)*0.5
				if nah_kreuzung(mo,2.0) or auf_fahrbahn(mo,ri,0.8):
					var aus=Vector3(n0.x,0,n0.y)
					L._tri(sk,Vector3(a1.x,y0,a1.y),Vector3(c1.x,y1,c1.y),Vector3(c1.x,y1-6.0,c1.y),aus)
					L._tri(sk,Vector3(a1.x,y0,a1.y),Vector3(c1.x,y1-6.0,c1.y),Vector3(a1.x,y0-6.0,a1.y),aus)
				n_ok+=1
				# Schnittkanten am Knoten merken (Richtung: vom Knoten weg)
				if kn0>=0:_ende(kn0,ri,Vector3(a0.x,y0,a0.y),Vector3(a1.x,y0,a1.y),m0)
				if kn1>=0:_ende(kn1,ri,Vector3(c0.x,y1,c0.y),Vector3(c1.x,y1,c1.y),-m1)
	n_ok+=_gehweg_ecken(so)
	n_ok+=_sackgassen_enden(so,sk,jr)
	L.koll_an=alt
	# Gefängnismauer (ovaler Ring)
	if not KNAST_WAND.is_empty():
		var c:Vector2=KNAST_WAND[0]-C;var y=KNAST_WAND[3]-H0;var grau=T(Color(0.7,0.7,0.68))
		for a in range(0,360,4):
			var p0=c+Vector2(cos(deg_to_rad(a))*KNAST_WAND[1],sin(deg_to_rad(a))*KNAST_WAND[2])
			var p1=c+Vector2(cos(deg_to_rad(a+4))*KNAST_WAND[1],sin(deg_to_rad(a+4))*KNAST_WAND[2])
			var m=(p0+p1)*0.5;var t=(p1-p0)
			if a>=84 and a<96:continue   # Tor
			var b=Basis(Vector3.UP,atan2(t.x,t.y))
			L.box(grau,Vector3(m.x,y+3.0,m.y),Vector3(0.8,6.0,t.length()+0.3),b,0.04);L.koll_box(Vector3(m.x,y+3.0,m.y),Vector3(0.8,6.0,t.length()+0.3),b)
			L.zyl(L.M.metall,Vector3(m.x,y+6.0,m.y),Vector3(m.x,y+6.6,m.y),0.35,1.1)
	print("NORD Gehwegstücke ",n_ok)
var ENDEN:={}
func _kreis_schnitt(a:Vector2,b:Vector2,c:Vector2,R:float)->float:
	# Parameter t in [0,1] auf a->b mit |p(t)-c|=R (der Übergang innen/außen)
	var d=b-a;var f=a-c
	var A=d.dot(d);var B=2.0*f.dot(d);var Cq=f.dot(f)-R*R
	var disk=B*B-4.0*A*Cq
	if A<1e-6 or disk<0.0:return 0.5
	var sq=sqrt(disk);var t1=(-B-sq)/(2.0*A);var t2=(-B+sq)/(2.0*A)
	if t1>=0.0 and t1<=1.0:return t1
	return clamp(t2,0.0,1.0)
func _ende(ji:int,ri:int,innen:Vector3,aussen:Vector3,weg:Vector2):
	if not ENDEN.has(ji):ENDEN[ji]=[]
	ENDEN[ji].append({"ri":ri,"i":innen,"o":aussen,"d":weg.normalized()})
func _gehweg_ecken(so)->int:
	var n=0;var ss=L._st(SCHUERZE_MAT if SCHUERZE_MAT!=null else T(Color(0.5,0.46,0.4)),true)
	for ji in ENDEN:
		var c:Vector2=JUNC[ji].p;var E:Array=ENDEN[ji]
		if E.size()<2:continue
		E.sort_custom(func(x,y):return (Vector2(x.o.x,x.o.z)-c).angle()<(Vector2(y.o.x,y.o.z)-c).angle())
		for k in E.size():
			var e1=E[k];var e2=E[(k+1)%E.size()]
			var o1=Vector2(e1.o.x,e1.o.z)-c;var o2=Vector2(e2.o.x,e2.o.z)-c
			var wink=fposmod(o2.angle()-o1.angle(),TAU)
			if wink>PI*0.95:continue   # dazwischen liegt eine Fahrbahn bzw. keine Ecke
			# zwei Seiten desselben Arms (Fahrbahn dazwischen): keine Ecke
			if e1.ri==e2.ri and e1.d.dot(e2.d)>0.8:continue
			var i1=Vector2(e1.i.x,e1.i.z);var i2=Vector2(e2.i.x,e2.i.z);var a1=Vector2(e1.o.x,e1.o.z);var a2=Vector2(e2.o.x,e2.o.z)
			var ym=(e1.i.y+e2.i.y)*0.5
			# Innenkante 0,5 m unter die Fahrbahn (wie die Gehwegbänder): _tri_frei schneidet exakt an der gelegten
			# Fahrbahn ab. Früher wurde der Eckpunkt K vom Asphalt weg geschoben -> Rasenkeil zwischen Ecke und Fahrbahn
			var j1=i1+(i1-a1).normalized()*0.5;var j2=i2+(i2-a2).normalized()*0.5
			var poly:Array;var hs:Array
			if e1.d.dot(e2.d)<-0.95:
				poly=[j1,j2,a2,a1];hs=[e1.i.y,e2.i.y,e2.o.y,e1.o.y]   # gerade gegenüber einer Einmündung
			else:
				var K=Geometry2D.line_intersects_line(j1,-e1.d,j2,-e2.d)
				var O=Geometry2D.line_intersects_line(a1,-e1.d,a2,-e2.d)
				if K==null or O==null or (K-c).length()>(i1-c).length()*1.6 or (O-c).length()>(a1-c).length()*1.8:
					# spitzer Winkel (Schnittpunkte weit weg): Lücke zwischen den Bandenden als Viereck schließen statt
					# offen zu lassen (Rasenkeil zwischen den Gehwegen); Überlappung schneidet _tri_frei ab
					poly=[j1,j2,a2,a1];hs=[e1.i.y,e2.i.y,e2.o.y,e1.o.y]
				else:
					poly=[j1,K,j2,a2,O,a1];hs=[e1.i.y,ym,e2.i.y,e2.o.y,ym,e1.o.y]
			var mid=Vector2.ZERO
			for q in poly:mid+=q
			mid/=poly.size()
			if auf_fahrbahn(mid,-1,0.2):continue
			var m3=Vector3(mid.x,ym,mid.y)
			for i in poly.size():
				var pa:Vector2=poly[i];var pb:Vector2=poly[(i+1)%poly.size()]
				_tri_frei(so,m3,Vector3(pa.x,hs[i],pa.y),Vector3(pb.x,hs[(i+1)%poly.size()],pb.y),GW)
			# Böschungsmauer unter der Außenkante
			var aus=[[3,4],[4,5]] if poly.size()==6 else [[2,3]]
			for e in aus:
				var pa:Vector2=poly[e[0]];var pb:Vector2=poly[e[1]]
				var A=Vector3(pa.x,hs[e[0]],pa.y);var B=Vector3(pb.x,hs[e[1]],pb.y)
				var nr=Vector3(((pa+pb)*0.5-mid).x,0,((pa+pb)*0.5-mid).y).normalized()
				L._tri(ss,A,A-Vector3(0,14,0),B-Vector3(0,14,0),nr);L._tri(ss,A,B-Vector3(0,14,0),B,nr)
			n+=1;e1["ecke"]=true;e2["ecke"]=true
	# Enden ohne Ecke (Einmündung in eine Straße ohne Gehweg): Gehweg bis an deren Fahrbahn verlängern,
	# sonst bleibt zwischen Gehwegende und Fahrbahn ein Stück Gelände (tiefer) frei
	var n_v=0;var GR=[]   # Grundstücke (große Bausätze): [inverse Transform, w/2, d]
	for pl in PLATZ:
		var kk=K.KITS.get(pl[0],null)
		if kk!=null and kk.w>=6.0:GR.append([pl[1].affine_inverse(),kk.w*0.5,kk.d,Vector2(pl[1].origin.x,pl[1].origin.z),Vector2(kk.w*0.5,kk.d).length()])
	for ji in ENDEN:
		for e in ENDEN[ji]:
			if e.get("ecke",false):continue
			var i0=Vector2(e.i.x,e.i.z);var o0=Vector2(e.o.x,e.o.z);var d:Vector2=-e.d
			var lg=0.0;var lmax=min(14.0,((i0+o0)*0.5-JUNC[ji].p).dot(-d))
			while lg<lmax:
				var m=(i0+o0)*0.5+d*(lg+0.5)
				# erst aufhören, wenn Mitte UND Außenkante auf der Fahrbahn sind: bei schräg einmündender Straße
				# blieb sonst ein Rasenkeil an der Außenseite (Überstand auf der Fahrbahn schneidet _tri_frei ab)
				if (auf_fahrbahn(m,-1,0.05) and auf_fahrbahn(o0+d*(lg+0.5),-1,0.05)) or _im_grund(o0+d*(lg+0.5),GR) or _im_grund(m,GR):break
				lg+=0.5
			if lg<0.25:continue
			var i1=i0+d*lg;var o1=o0+d*lg;var y=e.i.y
			var ein=(i0-o0).normalized()*0.5;var j0=i0+ein;var j1=i1+ein   # Innenkante bis unter die Fahrbahn
			_tri_frei(so,Vector3(j0.x,y,j0.y),Vector3(o0.x,e.o.y,o0.y),Vector3(o1.x,e.o.y,o1.y),GW)
			_tri_frei(so,Vector3(j0.x,y,j0.y),Vector3(o1.x,e.o.y,o1.y),Vector3(j1.x,y,j1.y),GW)
			var nr=Vector3((o0-i0).x,0,(o0-i0).y).normalized()
			var A=Vector3(o0.x,e.o.y,o0.y);var B=Vector3(o1.x,e.o.y,o1.y)
			L._tri(ss,A,A-Vector3(0,14,0),B-Vector3(0,14,0),nr);L._tri(ss,A,B-Vector3(0,14,0),B,nr)
			n_v+=1
	print("NORD Gehweg-Ecken ",n," verlängert ",n_v)
	return n
func wege():
	var dreck=L._toon(Color(0.4,0.34,0.25))
	var alt=L.koll_an;L.koll_an=true   # Wege begehbar (sonst sinkt man durch: "Kollision_tiefer")
	for w in WEGE:
		var a:Vector2=w.a;var b:Vector2=w.b;var d=(b-a).normalized();var n=Vector2(-d.y,d.x)*1.5
		var m=dreck if w.stil in ["ghetto","redneck","farm","dorf"] else L.M.pflaster
		var so=L._st(m,true);var ya=hy(a)+0.1;var yb=hy(b)+0.1
		# über _tri_frei: Wegstücke überlappen sich an Knicken und mit Gehwegen nicht mehr (doppelte Fläche)
		_tri_frei(so,Vector3(a.x+n.x,ya,a.y+n.y),Vector3(b.x+n.x,yb,b.y+n.y),Vector3(b.x-n.x,yb,b.y-n.y),GW)
		_tri_frei(so,Vector3(a.x+n.x,ya,a.y+n.y),Vector3(b.x-n.x,yb,b.y-n.y),Vector3(a.x-n.x,ya,a.y-n.y),GW)
	L.koll_an=alt
func strassenrand():
	for ri in ROADS.size():
		var r=ROADS[ri]
		if not r.stadt or r.typ=="gasse":continue
		var s=10.0;var prev=null;var Lg:float=r.S[-1]
		while s<Lg-6.0:
			var b=bei(r,s);var p:Vector2=b[0];var t:Vector2=b[1];var n=Vector2(-t.y,t.x)
			var q=p+n*(r.w+0.6);var st=stil(q);var y=y_bei(r,s)+0.11
			if not nah_kreuzung(q,3.0) and frei(q,ri)>0.5:
				if st in ["ghetto","dorf","redneck","farm"]:
					var top=GL.mast(Vector3(q.x,y,q.y))
					if prev!=null and top.distance_to(prev)<40.0:GL.kabel(prev,top,0.9)
					prev=top
				else:L._laterne(Vector3(q.x,y,q.y),Vector3(-n.x,0,-n.y));prev=null
			else:prev=null
			s+=30.0
func parken_strasse():
	var kinds=["c_wartburg","c_muscle","c_e30","c_luxus","c_trabant","c_kompakt","c_suv","c_jdm"]
	for ri in ROADS.size():
		var r=ROADS[ri]
		if not r.stadt or r.typ=="gasse":continue
		var s=8.0
		while s<r.S[-1]-8.0:
			s+=rng.randf_range(8,16)
			if rng.randf()>0.18:continue
			var b=bei(r,s);var p:Vector2=b[0];var t:Vector2=b[1];var sd=[-1,1][rng.randi()%2];var n=Vector2(-t.y,t.x)*sd
			var q=p+n*(r.w-1.15)
			var ok=not nah_kreuzung(q,10.0)
			for e in [q+t*2.4+n*1.0,q-t*2.4+n*1.0,q+t*2.4-n*1.0,q-t*2.4-n*1.0]:
				var ns=naechst(e)
				if ns[2]!=ri or ns[3]>r.w-0.15:ok=false
			if not ok:continue
			var h=t*(-sd)
			PARK.append([kinds[rng.randi()%kinds.size()],Transform3D(Basis(Vector3.UP,atan2(h.x,h.y)),Vector3(q.x,y_bei(r,s)+0.07,q.y))])

# ---------------- Gelände-Zielhöhen ----------------
func gelaende_ziel():
	var t0=Time.get_ticks_msec()
	# 1) Stadtmaske: geglättete Höhe, Übergang 40 m
	var dist=PackedInt32Array();dist.resize(GNX*GNZ);dist.fill(99999);var q=[]
	for j in GNX*GNZ:
		if MASKE[j]==1:dist[j]=0;q.append(j)
	_bfs(dist,q,4)
	for j in GNX*GNZ:
		if dist[j]>4 or WASSER[j]==1 or not is_nan(TH[j]):continue
		TH[j]=lerp(HS[j],NAT[j],smoothstep(0.0,4.0,float(dist[j])))
	# 2) Grundstücks-Terrassen
	LOT=PackedByteArray();LOT.resize(GNX*GNZ)
	for e in TERR:
		var P:Array=e[0];var h:float=e[1]
		var mn=Vector2(INF,INF);var mx=-mn
		for p in P:mn=Vector2(min(mn.x,p.x+C.x),min(mn.y,p.y+C.y));mx=Vector2(max(mx.x,p.x+C.x),max(mx.y,p.y+C.y))
		var poly=PackedVector2Array();for p in P:poly.append(p+C)
		for k in range(_kz(mn.y),_kz(mx.y)+1):
			for i in range(_ix(mn.x),_ix(mx.x)+1):
				if i<0 or k<0 or i>=GNX or k>=GNZ:continue
				if Geometry2D.is_point_in_polygon(Vector2(GX0+i*MST,GZ0+k*MST),poly):TH[k*GNX+i]=h;LOT[k*GNX+i]=1
	# Rand: das Gelände wird zwischen den 10-m-Punkten gemittelt – auch die Punkte um das Grundstück herum
	# (bis eine Zelle diagonal) bekommen die Terrassenhöhe, sonst steigt der Hang ins Grundstück hinein und
	# sticht durch Terrasse/Boden. Wo zwei Grundstücke sich nahekommen, gilt die tiefere Höhe.
	var tpad=MST*1.45
	for e in TERR:
		var P:Array=e[0];var h:float=e[1]
		var mn=Vector2(INF,INF);var mx=-mn
		for p in P:mn=Vector2(min(mn.x,p.x+C.x),min(mn.y,p.y+C.y));mx=Vector2(max(mx.x,p.x+C.x),max(mx.y,p.y+C.y))
		var poly=PackedVector2Array();for p in P:poly.append(p+C)
		for k in range(_kz(mn.y-tpad),_kz(mx.y+tpad)+1):
			for i in range(_ix(mn.x-tpad),_ix(mx.x+tpad)+1):
				if i<0 or k<0 or i>=GNX or k>=GNZ:continue
				var jt=k*GNX+i
				if WASSER[jt]==1:continue
				var gp=Vector2(GX0+i*MST,GZ0+k*MST);var dmin=INF
				for qi in poly.size():
					var pa2:Vector2=poly[qi];var pb2:Vector2=poly[(qi+1)%poly.size()]
					dmin=min(dmin,gp.distance_to(Geometry2D.get_closest_point_to_segment(gp,pa2,pb2)))
				if dmin>tpad:continue
				# auch Kernpunkte eines höheren Nachbargrundstücks werden abgesenkt: dessen Gartenmauern reichen
				# 3 m tief (Stützmauer), sonst stiege dessen Terrasse in dieses Grundstück hinein
				if LOT[jt]==0:TH[jt]=h;LOT[jt]=2
				else:TH[jt]=min(TH[jt],h)
	# 3) Straßen: Fahrbahn plus eine Rasterzelle Rand flach auf Profilhöhe (sonst sticht das Gelände
	#    zwischen den 10-m-Punkten durch den Asphalt), danach Böschung – je größer der Höhenunterschied, desto breiter
	var best={}   # j -> [abstand, zielhöhe, w, stadt, böschung]
	var unter={}  # j -> niedrigste Fahrbahnhöhe aller Straßen, deren Fahrbahnband die Zelle überdeckt
	for r in ROADS:
		var P:PackedVector2Array=r.P;var Y:PackedFloat32Array=r.Y
		var wk=r.w+r.sw
		for i in P.size()-1:
			var a=P[i]+C;var b=P[i+1]+C;var Lg=a.distance_to(b);var s=0.0
			while s<=Lg:
				var p=a.lerp(b,s/max(Lg,0.01));var y=lerp(Y[i],Y[i+1],s/max(Lg,0.01))+H0
				var R:float
				if r.stadt:R=wk+MST*1.2
				else:
					var dh=abs(y-G0._nat(p.x,p.y))
					R=wk+MST*1.5+clamp(dh*2.0+8.0,16.0,80.0)
				for k in range(_kz(p.y-R),_kz(p.y+R)+1):
					for ii in range(_ix(p.x-R),_ix(p.x+R)+1):
						if ii<0 or k<0 or ii>=GNX or k>=GNZ:continue
						var d=Vector2(GX0+ii*MST,GZ0+k*MST).distance_to(p)
						if d>R:continue
						var j=k*GNX+ii
						if d<=(wk+1.0 if r.stadt else wk+MST*1.5):unter[j]=min(unter.get(j,INF),y-0.12)
						if not best.has(j) or best[j][0]>d:best[j]=[d,y,wk,r.stadt,R]
				s+=4.0
	for j in best:
		var e=best[j];var d:float=e[0];var y:float=e[1];var wk:float=e[2];var R:float=e[4]
		var basis=TH[j] if not is_nan(TH[j]) else NAT[j]
		if e[3]:
			if d<=wk+1.0:TH[j]=y-0.12
			else:TH[j]=min(basis,y-0.06)   # Stadt: nur absenken (Grundstücke bleiben auf ihrer Terrasse)
		else:
			var band=wk+MST*1.5
			if d<=band:TH[j]=y-0.12
			elif LOT[j]==0:TH[j]=lerp(y-0.12,basis,smoothstep(band,R,d))
	# zuletzt: unter jeder Fahrbahn höchstens auf der niedrigsten Straßenhöhe -> nie Gelände im Belag
	for j in unter:TH[j]=unter[j]
	print("NORD Gelände-Ziel ",Time.get_ticks_msec()-t0," ms, Straßenzellen ",best.size())
