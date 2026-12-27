"""Run with background Blender. See docs/performance/RELAY.md for the recipe."""
import bpy
import json
import math
import random
import struct
import numpy as np
from functools import lru_cache
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from pathlib import Path

root = Path(__file__).resolve().parents[2]
work = root / "run/relay-study"
source = work / "relay-source.bin"
target = root / "artwork/3d/models/relay.bin"
up = Vector((0, 1, 0))


class Batch:
    def __init__(self, file=None):
        self.points, self.normals, self.colors, self.faces = [], [], [], []
        if file:
            vertices, indices = struct.unpack("<II", file.read(8))
            for values in [self.points, self.normals]:
                values.extend(Vector(v) for v in struct.iter_unpack("<3f", file.read(vertices * 12)))
            self.colors.extend(struct.iter_unpack("<4f", file.read(vertices * 16)))
            self.faces.extend(struct.iter_unpack("<3I", file.read(indices * 4)))

    def vertex(self, point, normal, color):
        self.points.append(point)
        self.normals.append(normal)
        self.colors.append(color)

    def write(self, file, tree):
        # Keep the material byte unchanged. Only nearby geometry (under
        # 27 cm) occludes diffuse skylight. No sun or clock in this bake.
        print(f"Baking {len(self.points)} points, {len(self.faces)} triangles", flush=True)
        file.write(struct.pack("<II", len(self.points), 3 * len(self.faces)))
        for values in [self.points, self.normals]:
            for value in values:
                file.write(struct.pack("<3f", *value))
        for p, normal, rgba in zip(self.points, self.normals, self.colors):
            ao = visibility(tree, p, normal) if rgba[3] > 0 else 1.
            file.write(struct.pack("<4f", rgba[0]*ao, rgba[1]*ao, rgba[2]*ao, rgba[3]))
        for face in self.faces:
            file.write(struct.pack("<3I", *face))


@lru_cache(None)
def linear(hex_code):
    rgb = [int(hex_code[i:i+2], 16)/255. for i in [0, 2, 4]]
    return tuple(x/12.92 if x < .04045 else ((x+.055)/1.055)**2.4 for x in rgb) + (int(hex_code[6:], 16)/255.,)


@lru_cache(None)
def type_mesh(word):
    letters = bpy.data.curves.new("Relay", "FONT")
    if word.isdigit():
        letters.font = bpy.data.fonts.load(str(root / "apps/client-godot/assets/atlas/DMSans.ttf"), check_existing=True)
    letters.body = word
    letters.align_x = "CENTER"
    letters.align_y = "CENTER"
    letters.space_character = 1.113
    letters.resolution_u = 4
    letters.extrude = .032
    letters.offset = .008
    letters.bevel_depth = .0055
    letters.bevel_resolution = 0
    obj = bpy.data.objects.new(word, letters)
    bpy.context.collection.objects.link(obj)
    view = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = view.to_mesh()
    mesh.calc_loop_triangles()
    points = [v.co.copy() for v in mesh.vertices]
    low = Vector(map(min, zip(*points)))
    high = Vector(map(max, zip(*points)))
    center = (high + low) * .5
    span = high - low
    # Split the caps from the bevel and vertical return, sharing smooth
    # edge normals around the curved strokes within each band.
    ids, verts, faces = {}, [], []
    for triangle in mesh.loop_triangles:
        face = []
        for loop in reversed(triangle.loops):
            index = mesh.loops[loop].vertex_index
            normal = mesh.corner_normals[loop].vector.copy()
            key = index, tuple(round(x, 3) for x in normal)
            if key not in ids:
                ids[key] = len(verts)
                verts.append(((points[index] - center)/span.x, normal))
            face.append(ids[key])
        faces.append(face)
    view.to_mesh_clear()
    return verts, faces


def lettering(batch, x, y, z, word, width, tone, yaw):
    verts, faces = type_mesh(word)
    start = len(batch.points)
    origin = Vector((x, y, z))
    right = Vector((math.cos(yaw), 0, -math.sin(yaw)))
    front = Vector((math.sin(yaw), 0, math.cos(yaw)))
    color = linear(tone)
    depth = .034 if width > 1 else .016
    thickness = 2 * max(v.z for v, n in verts)
    if word.isdigit():
        width = .207/(2*max(v.y for v, n in verts))
    for v, n in verts:
        pos = origin + right*(v.x*width) + up*(v.y*width) + front*(v.z*depth/thickness)
        normal = right*n.x + up*n.y + front*n.z
        shade = .47 + .53 * max(n.z, 0.)
        batch.vertex(pos, normal, tuple(c*shade for c in color[:3]) + (217/255.,))
    batch.faces.extend(tuple(start+i for i in face) for face in faces)


def leaf(b, base, angle, reach, height, drop, width, hue, steps=4):
    # Folded midrib, arch and individual point normals. Reverse winding
    # shares the blade's top light, approximating transmission through it.
    length = Vector((math.cos(angle), 0, math.sin(angle)))
    side = length.cross(up)
    color = linear(hue + "d8")
    for j in range(steps+1):
        t = j/steps
        center = base + length*(reach*t*(.4+.6*t)) + up*(height*t-drop*t*t)
        tangent = length*(reach*(.4+1.2*t)) + up*(height-2.*drop*t)
        normal = side.cross(tangent).normalized()
        radius = width * (.06 + math.sin(t*2.94+.2)**.72)
        start = len(b.points)
        for s in [-1., 0., 1.]:
            tone = (.3+.76*t) * (1.17 if not s else .94)
            point = center+side*(s*radius)+normal*(radius*.25 if not s else 0.)
            b.vertex(point, (normal+side*(s*.31)).normalized(),
                     tuple(c*tone for c in color[:3]) + color[3:])
        if j:
            for k in (start, start+1):
                b.faces.extend([(k-3,k,k+1),(k-3,k+1,k-2),(k+1,k,k-3),(k-2,k+1,k-3)])


def twig(batch, start, end, radius):
    axis = (end-start).normalized()
    u = axis.cross(up).normalized()
    v = axis.cross(u)
    bark = linear("72503b78")
    first = len(batch.points)
    for j in range(5):
        theta = j*math.tau/5
        normal = u*math.cos(theta)+v*math.sin(theta)
        batch.vertex(start+normal*radius, normal, bark)
        batch.vertex(end+normal*(radius*.42), normal, bark)
        a, b = first+2*j, first+2*((j+1)%5)
        batch.faces.extend([(a,a+1,b),(b,a+1,b+1)])


def overhang(batch):
    # Alternate leaves grow in short sprays below the denser crown.
    # These endpoints are relative to the planter, in street metres.
    # Older versions chose the twigs after 1,320 draws from this stream.
    # Keep their surveyed silhouettes stable across planting changes.
    r = random.Random(74082).random
    for _ in range(1320):
        r()
    elbow, tip = Vector((-.96,7.91,-.58)), Vector((-3.47,5.55,-1.82))
    for i in range(14):
        axis = i*2.4
        start = elbow.lerp(tip, min(1.,.36+i*.081))
        joint = start+Vector((.73*math.sin(axis), -.26+.53*r(), -.57-.3*r()))
        twig(batch,start,joint,.031)
        for j in range(3):
            angle = axis+j*2.1
            end = joint + Vector((.61*math.cos(angle), -.11-.41*r(), .6*math.sin(angle)))
            twig(batch,joint,end,.014)
            for k in range(8):
                turn = angle+(1 if k%2 else -1)*(.76+.81*r())
                base = joint.lerp(end,.36+k*.091)
                leaf(batch,base,turn,.142+.125*r(),.08+.16*r(),.197+.132*r(),.033+.026*r(),
                     ["b3c333","82a22f","52742c","95ad36","c9c54b"][(i+k)%5],4)


def axis_at(angle):
    return Vector((math.cos(angle), 0., math.sin(angle)))


def lit(color, amount):
    return tuple(channel*amount for channel in color[:3]) + color[3:]


def blade(b, base, angle, length, rise, bend, width, tint, stripe=False):
    # The outside blades arch and bow under their own weight while the
    # young blades in the middle stay upright. Fold the blade along a
    # lighter rib. A single shared tip avoids a square end on fine grass.
    direction = axis_at(angle)
    cross = direction.cross(up)
    curl = .375*math.sin(angle*7.)
    for j, t in enumerate((0., .336, .61, .828, 1.)):
        span = direction + cross*(curl*t)
        spine = base + span*(length*t*(.58+.42*t)) + up*(rise*t+bend*t*(1.-t))
        slope = span*(length*(.58+.84*t)) + up*(rise+bend*(1.-2.*t))
        face = (cross.cross(slope).normalized() + up*.31).normalized()
        row = len(b.points)
        if j==4:
            b.vertex(spine,face,lit(tint,1.06))
            b.faces.extend([(row-3,row,row-2),(row-2,row,row-1),
                            (row-2,row,row-3),(row-1,row,row-2)])
            continue
        w = width*((.46,1.,.839,.55) if stripe else (.155,.84,1.,.635))[j]
        for side in (-1,0,1):
            p = spine + cross*(side*w) + face*(0. if side else w*.32)
            n = (face+cross*(side*.335)).normalized()
            color = tint
            if stripe and side == -1:
                color = linear("f0cf59d8")
            b.vertex(p,n,lit(color,(.315,.69,.887,.973)[j]*(.836 if side else 1.16)))
        if j:
            for k in (row,row+1):
                b.faces.extend([(k-3,k,k+1),(k-3,k+1,k-2),(k+1,k,k-3),(k-2,k+1,k-3)])


def stalk(b, start, end, radius, color):
    # Closed triangular section so fine stems remain visible side-on.
    direction = (end-start).normalized()
    u = direction.cross(Vector((1.,0.,0.))).normalized()
    v = direction.cross(u)
    first = len(b.points)
    for i in range(3):
        a = i*math.tau/3
        edge = u*math.cos(a)+v*math.sin(a)
        n = (edge+up*.57).normalized()
        b.vertex(start+edge*radius,n,lit(color,.54))
        b.vertex(end+edge*(radius*.68),n,color)
        p,q = first+i*2, first+2*((i+1)%3)
        b.faces.extend([(p,p+1,q),(q,p+1,q+1)])


def fountain_grass(b, r, x, z, scale, plumes):
    # A drooping fountain of yellow-green leaves below a fan of creamy
    # foxtails. Each flower head has a solid core, with thinning whorls
    # of awns reaching out along it. Avoid alpha cards at the skyline.
    base = Vector((x,.502,z))
    greens = [linear(h+"d8") for h in ("8d9422","aca32e","738525","8b7e24")]
    count = 43 if plumes else 21
    for j in range(count):
        angle = j*2.4+r()*.27
        pos = base + axis_at(angle)*(.047*scale)
        t = (j+r())/count
        length = (.327-.17*t+r()*.067)*scale
        height = (.057+.294*t+.104*r())*scale
        blade(b,pos,angle,length,height,.55*scale,(.016+.013*r())*scale,greens[j%4],j%3!=2)
    for j in range(plumes):
        angle = j*2.4+.22*r()
        t = math.sqrt((j+.2)/plumes)
        tip = base + (axis_at(angle)*(.438*t)+up*(.694-.285*t*t+.073*r()))*scale
        start = base + axis_at(angle)*(.128*t*scale)
        axis = (tip-start).normalized()
        head = tip-axis*((.221+.093*r())*scale)
        stalk(b,start,head,.0054*scale,linear("c18839d8"))
        u = axis.cross(Vector((1.,0.,0.))).normalized()
        v = axis.cross(u)
        first = len(b.points)
        for i in range(4):
            edge = (u,v,-u,-v)[i]
            n = (edge+up*.74).normalized()
            b.vertex(head,n,linear("ae7027d8"))
            b.vertex(head.lerp(tip,.384)+edge*(.021*scale),n,linear("c88d41d8"))
            b.vertex(tip,n,linear("d2b28bd8"))
            a,c = first+3*i,first+3*((i+1)%4)
            b.faces.extend([(a,a+1,c+1),(a+1,a+2,c+1)])
        for i in range(16):
            turn = angle+2.4*i
            s = (i+r()*.72)/17.
            edge = u*math.cos(turn)+v*math.sin(turn)
            anchor = head.lerp(tip,s)
            along = axis*((.042+.039*r())*scale)
            breadth = (.034-.021*s)*scale
            normal = (up+edge*.58).normalized()
            k = len(b.points)
            b.vertex(anchor,normal,linear("c28038d8"))
            b.vertex(anchor+along*.45+edge*breadth,normal,linear("c89755d8"))
            b.vertex(anchor+along+edge*(breadth*1.11),normal,linear("d0b48bd8"))
            b.faces.extend([(k,k+1,k+2),(k+2,k+1,k)])


def shrub(b, r, x, z, scale, count=16):
    # A broad mound supports contrasting light new growth. Alternate
    # the leaves around a common stem so the centres read as clusters.
    root = Vector((x,.493,z))
    crown = root + up*(.229*scale)
    stalk(b,root,crown,.023*scale,linear("516029d8"))
    for j in range(count):
        t = (j+r())/count
        angle = j*2.4+.38*r()
        start = root.lerp(crown,t)
        span = (.301+.17*r()-.15*t*t)*scale
        tint = ("3f6123","548326","729326","90a528")[int(t*4)]
        blade(b,start,angle,span,(.024+.25*t*t+.17*r())*scale,
              (.54+.46*r())*scale,(.047+.038*r())*scale,linear(tint+"d8"))


def marigolds(b, r, x, z, scale):
    # A dense dome of separate heads at different heights and inclinations.
    # Overlapping cups of outer petals enclose a shorter, warmer inner ring.
    base = Vector((x,.502,z))
    for j in range(10):
        t = math.sqrt(j/10.)
        angle = j*2.4+r()*.28
        outward = axis_at(angle)
        position = base + outward*((.194+.036*r())*t*scale)
        crown = position + up*((.305+.071*r()-.119*t*t)*scale)
        start = base.lerp(position,.66)
        stalk(b,start,crown,.006*scale,linear("5c841dd8"))
        for i in range(3):
            blade(b,start.lerp(crown,.136+i*.214),angle+i*2.4,
                  (.125+.052*r())*scale,(-.009+.043*r())*scale,
                  .179*scale,.036*scale,linear(("567828","71991f","879e25")[i]+"d8"))
        radius = (.048+.021*r())*scale
        axis = (up + outward*(.65*t) + Vector((0.,0.,-.48))).normalized()
        u = axis.cross(Vector((1.,0.,0.))).normalized()
        v = axis.cross(u)
        hue = linear(("dc5622","e1471d","e9712d")[j%3]+"d8")
        for ring,count in enumerate((9,6)):
            for i in range(count):
                turn = i*math.tau/count+angle+.29*ring
                ray = u*math.cos(turn)+v*math.sin(turn)
                cross = ray.cross(axis)
                radial = ray*((1.-.42*ring)*radius)
                side = cross*(radius*(.319-.064*ring))
                lift = axis*((.131+.276*ring+r()*.135)*radius)
                point = crown + lift + radial
                n = (axis+.38*ray).normalized()
                k = len(b.points)
                edge = linear("ef8639d8") if ring else hue
                b.vertex(crown,n,lit(hue,.59))
                b.vertex(point+side-radial*.24,(n+axis*.27+cross*.47).normalized(),lit(edge,1.08))
                b.vertex(point+axis*(.108*radius),n,lit(edge,1.06))
                b.vertex(point-side-radial*.24,(n+axis*.27-cross*.47).normalized(),edge)
                b.faces.extend([(k,k+1,k+2),(k,k+2,k+3),(k,k+2,k+1),(k,k+3,k+2)])
        k = len(b.points)
        b.vertex(crown+axis*(radius*.61),axis,linear("f6cc72d8"))
        for i in range(7):
            turn = i*math.tau/7
            ray = u*math.cos(turn)+v*math.sin(turn)
            b.vertex(crown+axis*(radius*.247)+ray*(radius*.39),
                     (axis+ray).normalized(),linear("e89239d8"))
            b.faces.append((k,k+1+(i+1)%7,k+1+i))


def mulch(b, r):
    # The soil tops out at .506 m. Sink the heels of the bark shards
    # below it, leaving a brighter split along the uneven upper ridge.
    tones = [linear(t+"78") for t in ("975633","82482b","b07046","653923","874323","784026")]
    for i in range(845):
        x,z = 1.98*(r()-.5), -.38+4.996*(r()-.5)
        if i<245:
            z = -2.89+1.011*r()
        if abs(x)<.29 and abs(z+2.455)<.28:
            continue
        if math.hypot(x-.45,z-1.27)<.26:
            continue
        axis = axis_at(math.tau*r())
        width = axis.cross(up)
        tip = axis*(.034+.044*r())
        side = width*(.014+.015*r())
        height = up*(.009+.011*r())
        center = Vector((x,.503,z))
        color = tones[i%len(tones)]
        start = len(b.points)
        for p in (tip, side-tip*.38, -tip, -side+tip*.13):
            b.vertex(center+p,(up+p*14.).normalized(),lit(color,.44))
        b.vertex(center+height+tip*.43+side*.38,(up+width*.39).normalized(),lit(color,1.24))
        b.vertex(center+height*.86-tip*.57,(up-width*.47).normalized(),color)
        b.faces.extend(tuple(start+p for p in face) for face in
                       ((0,1,4),(1,5,4),(1,2,5),(2,3,5),(3,4,5),(3,0,4)))


def planter():
    b = Batch()
    overhang(b)
    r = random.Random(7219).random
    mulch(b,r)
    # Work in the west bed's local coordinates. The other side reuses
    # this mesh mirrored about X. The sign sits at (0,-2.455), the trunk
    # at (.45,1.27). Leave the post feet, nuts and roots visible.
    for x,z,size,count in ((.665,-2.337,.994,34),(.816,-2.55,.778,0),(-.85,-2.622,.749,0),
                           (.672,-.46,.787,13),(-.642,1.38,.83,19),(.836,1.85,.64,0)):
        fountain_grass(b,r,x,z,size,count)
    for x,z,size in ((.467,-2.711,.402),(.65,-2.403,.43),(-.432,-2.315,.42),(-.398,-1.912,1.061),
                     (-.693,-1.988,.764),(-.798,-1.291,.889),(.171,-1.636,.728),(.51,-1.587,.625),
                     (.116,-.871,.751),(-.697,-.491,.803),(.59,.056,.764),(-.68,.427,.977),
                     (.116,.703,.705),(-.141,1.323,.667),(-.647,1.818,.497),(.363,1.807,.413)):
        shrub(b,r,x,z,size)
    marigolds(b,r,-.522,-2.58,1.)
    marigolds(b,r,-.778,.041,.78)
    return b


def acceleration(batches):
    points, faces = [], []
    for batch in batches:
        start = len(points)
        points.extend(batch.points)
        faces.extend(tuple(start+i for i in face) for face in batch.faces)
    return BVHTree.FromPolygons(points, faces, all_triangles=True)


samples = [Vector((math.cos(i*2.4)*math.sqrt((i+.5)/18), math.sqrt(1-(i+.5)/18),
                   math.sin(i*2.4)*math.sqrt((i+.5)/18))) for i in range(18)]


def visibility(tree, point, normal):
    origin = point + normal*.002
    orient = up.rotation_difference(normal)
    total = 0.
    for direction in samples:
        d = tree.ray_cast(origin, orient@direction, .27)[3]
        if d is not None:
            total += 1.-d/.27
    return max(.32, 1.-.82*total/len(samples))


def lettering_map(tree, center, span):
    # Orthographic height over the enamel. The long fascia and the pylon
    # have different texel aspect ratios. Always integrate in metres.
    size = 512
    depth = .034
    height = np.zeros((size, size), dtype=np.float32)
    dx, dy = span[0]/size, span[1]/size
    facing = Vector((0, 0, 1))
    for i in range(size):
        y = center[1]+(i+.5-size*.5)*dy
        for j in range(size):
            x = center[0]-(j+.5-size*.5)*dx
            d = tree.ray_cast(Vector((x, y, center[2]-.07)), facing, .0695)[3]
            if d is not None:
                height[i,j] = min(1., (.07-d)/depth)
    # Diffuse view factor for parallel surfaces, h² / (π * (h² + r²)²).
    # Integrate the cap plus the closer returns. Pad the silhouette to
    # prevent any contact from wrapping onto the opposite panel edge.
    axis = np.fft.fftfreq(2*size)*2*size
    r2 = (axis[None,:]*dx)**2+(axis[:,None]*dy)**2
    solid = np.fft.rfft2(np.pad(height, ((0,size),(0,size))))
    occlusion = np.zeros_like(height)
    for h, weight in ((depth, .75), (.009, .25)):
        kernel = h*h / (r2+h*h)**2
        blur = np.fft.irfft2(solid*np.fft.rfft2(kernel/kernel.sum()))
        occlusion += weight*blur[:size, :size]
    assert .01 < height.mean() < .55 and height.max() > .98, "Missing raised type"
    return height, occlusion


def relief(tree):
    post = lettering_map(tree, (-11.92, 3.515, -2.640), (2.303, 1.756))
    fascia = lettering_map(tree, (-6.79, 4.61, -4.2), (3.12, .58))
    data = np.stack((*post, *fascia), axis=-1)
    return np.rint(np.clip(data, 0., 1.)*255.).astype("uint8").tobytes()


with source.open("rb") as file:
    shell = Batch(file)
    reduced = file.read(4*struct.unpack("<I",file.read(4))[0])
    hardware = Batch(file)
    shell_faces = len(shell.faces)
    for data in json.load(file):
        lettering(shell if data[4] > 1 else hardware, *data)
    # At distance the letters still cast their own shadows.
    reduced += np.asarray(shell.faces[shell_faces:], dtype="<u4").tobytes()
flowers = planter()
building = acceleration([shell, hardware])
garden = acceleration([flowers])
with target.open("wb") as file:
    file.write(b"RLY4")
    shell.write(file, building)
    file.write(struct.pack("<I", len(reduced)//4))
    file.write(reduced)
    print(f"Distant shell {len(reduced)//12} triangles")
    hardware.write(file, building)
    flowers.write(file, garden)
    file.write(relief(building))
print("Relay", target.stat().st_size, "bytes")
