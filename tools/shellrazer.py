"""Run with Blender 5.1 in background from the Telhi root."""
import bpy, bmesh, struct
from pathlib import Path
from math import sin,cos,pi,sqrt
from mathutils import Vector as V
root=Path.cwd()/'assets/models/shellrazers'
root.mkdir(parents=True,exist_ok=True)
B=bpy
scene=B.context.scene
B.ops.wm.read_factory_settings(use_empty=True)
scene=B.context.scene
scene.render.engine='CYCLES'
scene.cycles.samples=5
scene.cycles.use_denoising=True
scene.cycles.max_bounces=3
scene.render.resolution_x=1060
scene.render.resolution_y=870
scene.render.resolution_percentage=100
scene.view_settings.view_transform='Standard'
scene.world=B.data.worlds.new('Sky')
scene.world.color=(.68,.73,.82)
B.context.preferences.filepaths.save_version=0
colors='818e45 66753b a9ad61 434f29 253422 455d32 536e39 688546 82964a c59456 e8bf74 ffe3a4 201d1b ecb33f fff1c5 813735 66391f 93552b b47239 d8994b 343638 66665b a0987c e1b76b a92f24 d64924 ffc14b 402b23 8d523a bb8259 314029 52643c'.split()
def linear(h):
    return tuple((int(h[i:i+2],16)/255)**1.04 for i in (0,2,4))+(1,)
im=B.data.images.new('Shellrazer_palette',width=256,height=128)
im.pixels[:]=[v for y in range(128) for x in range(256) for v in linear(colors[x//32+8*(y//32)])]
im.filepath_raw=str(root/'Palette.png')
im.file_format='PNG'
im.save()
im.pack()
mat=B.data.materials.new('Telhi | hand painted palette')
mat.use_nodes=True
nt=mat.node_tree
tex=nt.nodes.new('ShaderNodeTexImage')
tex.image=im
bs=nt.nodes.get('Principled BSDF')
bs.inputs['Roughness'].default_value=.86
nt.links.new(tex.outputs[0],bs.inputs['Base Color'])
def start(name):
    global g
    g=geo.setdefault(name,([],[],[]))
def add(verts,faces,c):
    vs,fs,cs=g
    n=len(vs)
    vs.extend(map(tuple,verts))
    fs.extend(tuple(n+i for i in f) for f in faces)
    cs.extend([c]*len(faces) if type(c)==int else c)
def loft(rows,c):
    n=len(rows[0])
    fs=[tuple(range(n))]
    cs=[c if type(c)==int else c[0]]
    for j in range(len(rows)-1):
        for i in range(n):
            a=j*n+i;b=j*n+(i+1)%n
            fs.append((a,b,b+n,a+n))
            cs.append(c if type(c)==int else c[j])
    fs.append(tuple(range(n*(len(rows)-1),n*len(rows))))
    add(sum(rows,[]),fs,cs+[cs[-1]])
def ring(x,y,z,a,b,n=10,tilt=0):
    return [(x+a*cos(t),y+b*sin(t),z+tilt*cos(t)) for t in [2*pi*i/n for i in range(n)]]
def ball(p,d,c,n=8):
    x,y,z=p;a,b,h=d
    loft([ring(x,y,z+h*sin(t),a*cos(t),b*cos(t),n) for t in (-1.42,-.65,0,.65,1.42)],c)
def tube(rows,c,n=10,thickness=1):
    # sections normal to the changing spine, from chest to chin
    loft([[(x-thickness*r*sin(t)*sin(phi),y+thickness*w*cos(t),z+thickness*r*sin(t)*cos(phi)) for t in [2*pi*i/n for i in range(n)]] for x,y,z,w,r,phi in rows],c)
def beam(p,q,w,h,c,n=4):
    p,q=V(p),V(q)
    axis=(q-p).normalized()
    u=axis.cross(V((0,0,1)) if abs(axis.z)<.99 else V((1,0,0))).normalized()
    v=axis.cross(u)
    r=.707107 if n==4 else .5
    loft([[pt+u*w*r*cos((2*i+1)*pi/n)+v*h*r*sin((2*i+1)*pi/n) for i in range(n)] for pt in (p,q)],c)
def box(x,y,z,a,b,h,c):
    beam((x-a/2,y,z),(x+a/2,y,z),b,h,c)
def profile(coords,y,w,c):
    loft([[(x,y+dy,z) for x,z in coords] for dy in (-w/2,w/2)],c)
LIFT=4.5
def dome(ad):
    return 2.35 if ad else 2.0

def animal(ad):
    global H,W
    H,W=(9,6.5) if ad else (10,6)
    H+=dome(ad)
    H=4.85+.8*(H-4.85)
    skin=1 if ad else 0
    start('body')
    loft([ring(0,0,z,a,b,16) for z,a,b in [(1.32,1.9,1.38),(1.57,3.8,2.91),(2.18,5.74,4.19),(3.12,7.11,W-.8),(4.31,7.9,W-.1),(5,7,5)]],[9,10,10,9,3])
    # segmented carapace with a stepped marginal lip and inset seams
    def surface(t,b,off=0):
        # The marginal band arches over the throat, fading into the second row.
        arch=max(0,cos(t))**17 * max(0,min(1,(.71-b)/.83))**2
        rise=(H-4.85+off)*sin(b) if b>=0 else ((H-4.85)/.8+off)*sin(b)
        return ((8+off-.52*arch)*cos(b)*cos(t),(W+off)*cos(b)*sin(t),
                4.85+rise-.28*cos(t)*cos(b)**2+2.72*arch)
    loft([[surface(i*pi/12,b,-.055) for i in range(24)] for b in (-.085,.15,.51,.96,1.32,1.56)],4)
    for j,(lo,hi,n) in enumerate([(-.12,.095,20),(.095,.53,14),(.53,1.01,10),(1.01,1.55,6)]):
        for i in range(n):
            t=(i+.5*(j%2))*2*pi/n
            a=pi/n-.005
            mid=(lo+hi)/2
            outline=[(-.84,0),(.84,0),(1,.25),(1,.78),(.78,1),(-.78,1),(-1,.78),(-1,.25)]
            rows=[]
            for k,e in [(1,-.13),(1,.115 if j else .32),(.84,.19 if j else .38)]:
                rows.append([surface(t+u*a*k,mid+(v-.5)*(hi-lo-.012)*k,e) for u,v in outline])
            tone=(5 if ad else 6)+(i*7+j)%2
            loft(rows,[4 if j else 5,tone+1])
            # broad centre with a lighter bevel
            g[2][-1]=tone
    # Continuous flared edge, with a dark underside and a lighter upper bevel.
    rim=[]
    for i in range(64):
        t=i*pi/32
        rim.append([(x,y,z+dz) for e,dz in [(-.14,.08),(.42,.07),(.67,.22),(.76,.13),(.71,-.065),(.28,-.19),(-.14,-.15)]
                    for x,y,z in [surface(t,-.111,e)]])
    for i in range(len(rim)):
        for j,c in enumerate([6,8,8,7,5,4,4]):
            k=(j+1)%7
            a,b=rim[i],rim[(i+1)%len(rim)]
            add([a[j],a[k],b[k],b[j]],[(0,1,2,3)],c)
    start('tail')
    tube([(-5.3,0,4,1.55,1.35,0),(-7.35,0,3.86,1.2,1.1,.24),(-9.5,0,2.84,.69,.61,.37),(-11.93,0,2.31,.04,.04,.13)],skin,8)
    for i in range(4):
        s=-1 if i%2 else 1
        x=4.28 if i<2 else -4.45
        y=s*(W-2.32)
        start('foot'+str(i))
        loft([ring(x+dx,y,z,a,b,10,k) for z,dx,a,b,k in [(0,.27,1.46,1.26,0),(.33,.26,1.56,1.37,0),(1.22,.13,1.38,1.19,.04),(3.87,-.14,1.22,1.13,.1),(6.11,-.19,1.29,1.16,0)]],[3,skin,skin,1])
        for j in (-1,0,1):
            xx=x+1.67-.28*abs(j)
            yy=y+j*.72
            loft([ring(xx+dx,yy,z,r,r*.92,5) for z,dx,r in [(.035,.09,.365),(.23,.055,.37),(.73,-.22,.26)]],[10,11])
        start('hip'+str(i))
        loft([ring(x+dx,y+s*dy,z,a,b,10,k) for z,dx,dy,a,b,k in [(.31,-.22,0,1.39,1.24,.14),(.56,-.21,0,1.64,1.46,.14),(.91,-.19,0,1.62,1.43,.12),(3.26,0,0,1.86,1.6,0),(4.65,-.08,-.24,1.73,1.54,-.24),(5.55,-.12,-.83,1.08,1.09,-.25)]],[3,2,skin,skin,1])
        if i<2:
            for j in range(2):
                beam((x-.67+j*.34,y+s*1.49,4.24-j*.65),(x+.38+j*.28,y+s*1.49,4.04-j*.65),.19,.43,2)
    start('neck')
    tube([(4.38,0,3.93,2.38,1.67,0),(6.65,0,3.58,2.17,1.57,.01),(8.68,0,3.72,1.98,1.56,.24),(10.39,0,4.49,1.78,1.57,.65),(11.46,0,5.79,1.56,1.5,1.01),(12.18,0,7.86,1.51,1.68,1.12),(12.66,0,9.1,1.47,1.69,1.29),(12.87,0,10.36,1.39,1.62,1.47)],skin,12,thickness=1.2)
    for j in range(7):
        for k in (8,9):g[2][1+j*12+k]=2 if not ad else 0
    start('skull')
    # One flat crown and two matching profiles along the pencil-thin grin.
    # x, cheek half-width, mouth line, crown, chin
    face=[(11.45,.79,8.35,10.03,8.29),(11.87,1.27,8.07,10.24,7.85),
          (12.66,1.49,8.06,10.24,7.84),(13.47,1.49,8.13,10.21,7.23),
          (14.08,1.49,9.03,10.18,7.38),(15.13,1.38,8.83,10.15,8.14),
          (15.48,1.13,8.86,9.89,8.49),(15.61,.82,8.93,9.46,8.78)]
    def crown(x,w,m,h,b):
        return [(x,w*u,m+(h-m)*t) for u,t in
            [(-1,0),(-1,.77),(-.79,1),(.79,1),(1,.77),(1,0)]]
    # Carry the nape down to the top two neck rings. The lower edge stays
    # with the skull when the jaw opens, so the back never swings out.
    def nape(x,w,m,h,b):
        lower={11.45:(11.41,.56,6.84),11.87:(11.79,1.03,6.92),12.66:(12.63,1.38,7.35)}
        row=crown(x,w,m,h,b)
        if x in lower:
            xx,ww,zz=lower[x]
            row[0],row[-1]=(xx,-ww,zz),(xx,ww,zz)
        return row
    loft([nape(*r) for r in face],skin)
    start('head')
    for s in (-1,1):
        # Stepped brow and a half-lidded graphic eye.
        profile([(11.32,10.45),(12.14,10.33),(12.05,10.52),(14.02,10.05),
                 (14,9.66),(11.44,9.98),(11.31,10.17),(11.56,10.15)],s*1.39,.51,skin)
        profile([(11.93,9.99),(13.83,9.75),(13.52,9.26),(12.67,9.23),(12.26,9.39)],s*1.488,.085,12)
        start('eye'+str(-s))
        profile([(12.24,9.87),(13.65,9.69),(13.42,9.36),(12.71,9.34),(12.43,9.45)],s*1.55,.055,14)
        profile([(13.07,9.78),(13.46,9.72),(13.36,9.36),(13.1,9.35)],s*1.595,.044,12)
        start('head')
    start('jaw')
    def chin(x,w,m,h,b):
        return [(x,w*u,m+(b-m)*t) for u,t in
            [(-1,0),(-.97,.44),(-.82,.79),(-.48,1),(.48,1),(.82,.79),(.97,.44),(1,0)]]
    # Extend the back and centre of the jaw into the throat, leaving the smile fixed.
    depth=[0,.14,.41,.55,.52,.22,.07,0]
    loft([chin(x,1.22 if x==12.66 else w,m,h,b-drop) for (x,w,m,h,b),drop in list(zip(face,depth))[2:]],skin)
    # Thin line wraps around the front, with no projecting lip.
    loft([[(x,-w-.009,m+.016),(x,w+.009,m+.016),(x,w+.009,m-.05),(x,-w-.009,m-.05)]
          for x,w,m,h,b in face[3:]+[(15.62,.82,8.93,0,0)]],12)
def towers(ad):
    deck=H+.48
    drop=(H-4.85)*.25
    locations={}
    def tower(id,x,y,w,n,top,flag=False):
        top+=dome(ad)-drop
        start(id)
        locations[id]=(V((x,y,deck)),w)
        r=w*.5-.14
        for s in (-1,1):
            yy=y+s*w*.33
            low=4.85+(H-4.85)*sqrt(max(0,1-(x/8)**2-(yy/W)**2))-.28*x/8-.09
            box(x,yy,low,1.21,.86,.34,20)
            box(x,yy,(low+deck)/2,.52,.47,deck-low,16)
            box(x,yy,deck-.31,1,.67,.37,20)
            beam((x,yy-.51,low+.22),(x,yy+.51,low+.22),.51,.51,21,8)
            box(x,yy+s*.53,low+.22,.24,.08,.24,23)
            for d in (-1,1):
                xx=x+d*r
                beam((xx,y+s*r,deck-.38),(xx-d*.12,y+s*(r-.12),top+.26),.24,.24,16)
                for z in (deck+.29,top-.34):box(xx,y+s*r,z,.37,.37,.24,23)
        for j in range(n+1):
            z=deck+(top-deck)*j/n
            box(x,y,z,w+.24,w+.21,.23,18)
            for s in (-1,1):
                box(x,y+s*r,z-.14,w+.57,.23,.28,16)
                box(x+s*r,y,z-.035,.25,w+.48,.26,17)
                for d in (-1,1):
                    if j<n:
                        beam((x+d*r,y+s*r,z+.93),(x+d*(r-.68),y+s*r,z+.09),.16,.19,17)
                    box(x+d*r,y+s*(r+.15),z,.28,.16,.31,21)
                if j<n and (id=='Keep' or ad and j==0):
                    for k in range(3):
                        box(x,y+s*(r-.1),z+.27+k*.33,w-.19,.14,.31,17+k%2)
                if id=='Keep' and j==n:
                    for k in (-1,0,1):
                        box(x+k*1.4,y+s*r,z+.41,.75,.35,.69,17)
                        box(x+s*r,y+k*1.4,z+.41,.35,.75,.69,17)
        if flag:
            x-=.39*w;y+=.39*w
            beam((x,y,top),(x,y,top+2.8),.13,.13,16,6)
            box(x,y,top+2.82,.2,.2,.23,26)
            start(id+'Flag')
            for j in range(6):
                a=j*.417;b=a+.43
                beam((x-a,y+.18*sin(a*2.5),top+1.89-.11*a),(x-b,y+.18*sin(b*2.5),top+1.89-.11*b),.055,1.48,24 if j<5 else 25)
            for s in (-1,1):
                profile([(x-1.23+.46*cos(i*pi/4),top+1.67+.32*sin(i*pi/4)) for i in range(8)],y+s*.12,.07,26)
                for d in (-1,1):
                    beam((x-1.23+d*.19,y+s*.11,top+1.83),(x-1.23+d*.38,y+s*.11,top+2.19),.07,.067,26)
    def bridge(a,b):
        start('PreviewBridges')
        p,w=locations[a];q,h=locations[b]
        v=(q-p).normalized()
        d=max(abs(v.x),abs(v.y))
        p=p+v*w*.5/d;q=q-v*h*.5/d
        beam(p,q,1 if ad else 1.82,.19,18)
        for s in (-1,1):
            o=V((-v.y,v.x,0))*s*(.48 if ad else .87)
            mid=(p+q)*.5+o+V((0,0,.26))
            for pt in (p,q):
                beam(pt+o,pt+o+V((0,0,.63)),.08,.08,16)
                beam(pt+o+V((0,0,.57)),mid,.055,.055,23)
    if ad:
        tower('Keep',0,0,3.98,3,18,True)
        tower('Rear',-5,0,3.31,3,16.95,True)
        tower('Front',5,0,2.4,2,14.7)
        for s,id in [(1,'Port'),(-1,'Starboard')]:
            tower(id+'A',2,s*4,2.43,2,13.78)
            tower(id+'B',-2,s*4,2.43,2,13.78)
            bridge(id+'A',id+'B');bridge(id+'A','Front');bridge(id+'B','Rear')
        bridge('Keep','Rear');bridge('Keep','Front')
    else:
        tower('Front',3.82,0,4.85,2,19.66)
        tower('Rear',-3.82,0,4.85,2,20,True)
        bridge('Rear','Front')
        beam((-1.55,0,17.24-drop),(1.55,0,17.07-drop),1.76,.17,18)
        for s in (-1,1):
            for x in (-1.55,1.55):
                beam((x,s*.85,17.03-drop),(x,s*.85,17.83-drop),.08,.08,16)
                beam((x,s*.85,17.83-drop),(0,s*.85,17.46-drop),.078,.078,23)
        # +Y is the animal's left when the nose points along +X.
        # Telescoping planks, stowed upright against the rear tower.
        x=-3.82
        length=(deck+LIFT)*1.52/3+.12
        beam((x-1.22,2.92,deck),(x+1.22,2.92,deck),.4,.4,20,8)
        box(x,2.67,deck,2.25,.7,.18,17)
        for k in range(3):
            y=2.93+k*.22
            for j in range(14):
                box(x,y,deck+length*(j+.5)/14,2.11,.18,length/14-.016,17+(j+k)%2)
        for s in (-1,1):
            box(x+s*.98,3.49,deck+length/2,.13,.13,length,16)
            beam((x+s*.97,2.22,deck+9.45),(x+s*.97,3.54,deck+length-.33),.085,.085,23,6)
        for z in (.32,length-.33):
            box(x,3.54,deck+z,2.21,.12,.29,20)
            for s in (-1,1):box(x+s*.89,3.63,deck+z,.15,.08,.15,22)
        for x in (-3.82,3.82):
            for i in range(2):
                a=x-2.3*(-1)**i
                b=x+2.3*(-1)**i
                beam((a,-3,deck+4.7*i),(b,-3,deck+4.7*(i+1)),1.38,.17,18)
                for k in range(11):
                    box(a+(b-a)*k/11,-3,deck+4.7*(i+k/11)+.095,.14,1.39,.12,17)
def make(name):
    global geo
    geo={}
    for mesh in list(B.data.meshes):
        if not mesh.users:B.data.meshes.remove(mesh)
    animal(name=='Adult')
    towers(name=='Adult')
    layout={}
    encoded={}
    count=0
    for id,(vs,fs,cs) in geo.items():
        dz=0 if id.startswith('foot') else LIFT
        if id in ('skull','head','jaw','eye1','eye-1'):
            # Scale all face pieces around the existing animation hinge.
            vs=[(13.47+1.2*(x-13.47),1.2*y,8.13+1.2*(z-8.13)) for x,y,z in vs]
            dz+=1.65
        if id.startswith(('foot','hip')):
            i=int(id[-1])
            cx=4.28 if i<2 else -4.45
            cy=(-1 if i%2 else 1)*(W-2.32)
            vs=[(cx+1.2*(x-cx),cy+1.2*(y-cy),z) for x,y,z in vs]
        vs=[(x,y,z+dz) for x,y,z in vs]
        mesh=B.data.meshes.new(id)
        mesh.from_pydata(vs,[],fs)
        mesh.materials.append(mat)
        uv=mesh.uv_layers.new()
        for poly,c in zip(mesh.polygons,cs):
            for j in poly.loop_indices:
                uv.data[j].uv=((c%8+.5)/8,(c//8+.5)/4)
        bm=bmesh.new();bm.from_mesh(mesh)
        if id=='body':bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.00001)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.to_mesh(mesh);bm.free();mesh.update()
        obj=B.data.objects.new(id,mesh);scene.collection.objects.link(obj)
        if id in ('neck','skull'):
            bm=bmesh.new();bm.from_mesh(mesh)
            bmesh.ops.triangulate(bm,faces=list(bm.faces))
            bm.to_mesh(mesh);bm.free();mesh.update()
        if id=='skull':
            neck=B.data.objects['neck']
            B.context.view_layer.objects.active=neck
            mod=neck.modifiers.new('Seamless skull and neck','BOOLEAN')
            mod.operation='UNION'
            mod.solver='EXACT'
            mod.object=obj
            B.ops.object.modifier_apply(modifier=mod.name)
            B.data.objects.remove(obj,do_unlink=True)
            # Relax only the junction. Leave the flat crown and smile perimeter
            # unchanged, giving the low-poly nape a broad, unbroken contour.
            bm=bmesh.new();bm.from_mesh(neck.data)
            junction=[v for v in bm.verts if v.co.x<12.95 and 11.2<v.co.z<14.45]
            for _ in range(3):
                bmesh.ops.smooth_vert(bm,verts=junction,factor=.44,use_axis_x=True,use_axis_y=True,use_axis_z=True)
            bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
            bm.to_mesh(neck.data);bm.free();neck.data.update()
    for obj in scene.objects:
        id=obj.name
        if id=='PreviewBridges':continue
        mesh=obj.data
        vs=[tuple(v.co) for v in mesh.vertices]
        bounds=[(min(a),max(a)) for a in zip(*vs)]
        layout[id]=[round((a+b)/2,5) for a,b in bounds]+[round(b-a,5) for a,b in bounds]
        # Store centered, Y-up geometry for client-side EditableMesh creation.
        mesh.calc_loop_triangles()
        center=V(layout[id][:3])
        raw=bytearray(struct.pack('<H',len(mesh.vertices)))
        q=[]
        for vert in mesh.vertices:
            x,y,z=vert.co-center
            coord=tuple(round(t*1000) for t in (x,z,-y))
            q.append(coord)
            raw.extend(struct.pack('<hhh',*coord))
        for tri in mesh.loop_triangles:
            a,b,c=[V(q[i]) for i in tri.vertices]
            if (b-a).cross(c-a).length_squared==0:continue
            u,v=mesh.uv_layers.active.data[tri.loops[0]].uv
            raw.extend(struct.pack('<HHHB',*tri.vertices,int(u*8)+8*int(v*4)))
        encoded[id]=raw.hex()
        obj.select_set(True)
        count+=len(mesh.loop_triangles)
    print(name,count,'triangles')
    B.ops.export_scene.gltf(filepath=str(root/(name+'.glb')),use_selection=True,export_yup=True,export_texcoords=True)
    with open('src/shared/Shellrazer'+name+'Geometry.luau','w') as out:
        out.write('-- Generated by tools/shellrazer.py. One hex stream per rigid part.\nreturn {\n')
        out.write('    palette = {'+', '.join('0x'+h for h in colors)+'},\n')
        for key,data in encoded.items():
            out.write('    ["'+key+'"] = "'+data+'",\n')
        out.write('}\n')
    return layout
def aim(obj,p):
    obj.rotation_euler=(V(p)-obj.location).to_track_quat('-Z','Y').to_euler()
def render(name):
    B.ops.mesh.primitive_plane_add(size=1800,location=(0,0,-.04))
    ground=B.context.object
    ground.name='Studio floor'
    gm=B.data.materials.new('Stone');gm.diffuse_color=(.62,.59,.48,1);ground.data.materials.append(gm)
    B.ops.object.light_add(type='SUN',location=(15,-16,30))
    light=B.context.object;light.data.energy=2.2;light.data.angle=.29;aim(light,(0,0,0))
    B.ops.object.camera_add()
    cam=B.context.object;scene.camera=cam
    cam.data.type='ORTHO';cam.data.ortho_scale=39
    for view,pos in [('Side',(0,-62,17)),('Angle',(30,55,35)),('Left',(52,31,39)),('Front',(60,0,15.6))]:
        if view=='Left' and name=='Adult':continue
        cam.data.ortho_scale=39 if name=='Adult' else {'Left':39,'Angle':41,'Side':39,'Front':37}[view]
        cam.location=pos
        target={'Side':(2,0,14.6),'Angle':(2,2,13.4),'Left':(2,0,13.7),'Front':(0,0,13.4)}
        aim(cam,target[view] if name=='Juvenile' else (2,0,12.6))
        scene.render.filepath=str(root/(name+view+'.png'))
        if view=='Angle':B.ops.wm.save_as_mainfile(filepath=str(root/(name+'.blend')))
        B.ops.render.render(write_still=True)
    for label,pos in [('Profile',(13.55,-30,15.72)),('Face',(28,27,20)),('Nape',(5,-16,17))]:
        cam.data.ortho_scale=8.4
        cam.location=pos
        aim(cam,(13.55,0,14.95))
        scene.render.filepath=str(root/(name+label+'.png'))
        B.ops.render.render(write_still=True)
layouts={}
for name in ['Juvenile','Adult']:
    B.ops.object.select_all(action='SELECT');B.ops.object.delete()
    layouts[name]=make(name)
    render(name)
    B.ops.object.select_all(action='SELECT');B.ops.object.delete()
    B.ops.import_scene.gltf(filepath=str(root/(name+'.glb')))
    assert {o.name for o in scene.objects}==set(layouts[name])
    for obj in scene.objects:
        points=[obj.matrix_world @ v.co for v in obj.data.vertices]
        ext=[(min(a),max(a)) for a in zip(*points)]
        values=[(a+b)/2 for a,b in ext]+[b-a for a,b in ext]
        assert max(abs(a-b) for a,b in zip(values,layouts[name][obj.name]))<.001,obj.name
    print('Verified import',name)
with open('src/shared/ShellrazerBounds.luau','w') as f:
    f.write('-- Generated by tools/shellrazer.py. Blender centers and dimensions.\nreturn {\n')
    for name,data in layouts.items():
        f.write('\t'+name+' = {\n')
        for key,values in data.items():
            f.write('\t\t["'+key+'"] = {'+', '.join(map(str,values))+'},\n')
        f.write('\t},\n')
    f.write('}\n')
