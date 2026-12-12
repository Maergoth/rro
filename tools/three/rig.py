"""Shared service rig and sampled action library. Source units are cells."""
import math
from math import sin,cos,pi,radians,acos,sqrt
import bpy
from mathutils import Vector,Quaternion

# Wardrobe proportions are identical in all twenty combinations.
HIP=1.51
KNEE=.83
ANKLE=.2
DROP=.82+.17
L1=HIP-KNEE
L2=KNEE-ANKLE
BEND=acos((DROP-KNEE)/L1)
REACH=L1*sin(BEND)
RANGE={"Idle":48,"Sit":32,"Seated":56,"Stand":32,"Walk":24}
CLIPS={}

def rot(axis,a):
    return Quaternion((1,0,0) if axis=="X" else (0,0,1),radians(a))

def create_armature(collection):
    data=bpy.data.armatures.new("Service rig")
    obj=bpy.data.objects.new("StaffRig",data)
    collection.objects.link(obj)
    bpy.context.view_layer.objects.active=obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    def joint(name,base,end,parent=None):
        b=data.edit_bones.new(name)
        b.head=Vector(base)*.5
        b.tail=Vector(end)*.5
        if parent:b.parent=data.edit_bones[parent]
    joint("Pelvis",(0,0,HIP),(0,0,1.68))
    joint("Spine",(0,0,HIP),(0,0,2.39),"Pelvis")
    joint("Head",(0,0,2.39),(0,0,3.25),"Spine")
    joint("Apron",(0,-.196,1.73),(0,-.196,1.21),"Spine")
    for side,sign in [("_L",1),("_R",-1)]:
        x=sign*.151312
        joint("Thigh"+side,(x,0,HIP),(x,0,KNEE),"Pelvis")
        joint("Shin"+side,(x,0,KNEE),(x,0,ANKLE),"Thigh"+side)
        joint("Foot"+side,(x,0,ANKLE),(x,-.22,.114),"Shin"+side)
        x=sign*.404528
        joint("UpperArm"+side,(sign*.318,.01,2.14),(x,-.061,1.917),"Spine")
        joint("Forearm"+side,(x,-.061,1.917),(x,-.134,1.716),"UpperArm"+side)
        joint("Hand"+side,(x,-.134,1.716),(x,-.204,1.5),"Forearm"+side)
    bpy.ops.object.mode_set(mode="OBJECT")
    data.display_type="STICK"
    obj.show_in_front=True
    return obj

def frame_pose(obj,clip,t,frame):
    transition=clip in ("Sit","Stand")
    walking=clip=="Walk"
    rest=clip in ("Seated","Idle")
    v=(t if clip=="Sit" else 1-t) if transition else (1 if clip=="Seated" else 0)
    ease=v*v*(3-2*v)
    phase=t*2*pi
    breath=(1-cos(phase))*.5 if rest else 0
    sway=sin(phase) if rest else 0
    tilt=sin(v*pi)**1.45
    shin=radians(15)*tilt
    thigh=-BEND*ease
    # Explicit two-link forward kinematics with the ankle fixed in world space.
    y=-L1*sin(thigh)-L2*sin(shin)
    z=ANKLE+L1*cos(thigh)+L2*cos(shin)
    lean=21*tilt+2.4*ease+1.6*breath
    turn=4*sway
    legs={}
    if walking:
        y=0
        for side,sign in [("_L",1),("_R",-1)]:
            a=phase+(pi if sign<0 else 0)
            # Constant stride on the support half. Lift the returning foot.
            u=(a%(2*pi))/pi
            x=(u*2-1) if u<1 else cos(pi*(u-1))
            back=sin((u-1)*pi)**2 if u>1 else 0
            legs[side]=(x*.458,back*.19)
        z=ANKLE+sqrt((L1+L2-.021)**2-(legs["_L"][0] if phase<=pi else legs["_R"][0])**2)
        lean=5
        turn=-5*cos(phase)
    targets={"Pelvis":Quaternion(),"Spine":rot("Z",turn*.37)@rot("X",lean),
             "Head":rot("Z",turn)@rot("X",lean*.51+breath*2+ease*3),
             "Apron":rot("X",-78*ease-18*tilt if not walking else -21*abs(cos(phase)))}
    for side,sign in [("_L",1),("_R",-1)]:
        walking_swing=0
        if walking:
            reach,lift=legs[side]
            vertical=z-ANKLE-lift
            dist=math.hypot(reach,vertical)
            beta=math.atan2(reach,vertical)
            sol=lambda a,b:acos(min(1,max(-1,(dist*dist+a*a-b*b)/(2*a*dist))))
            thigh=beta-sol(L1,L2)
            shin=beta+sol(L2,L1)
            walking_swing=sign*22*cos(phase)
        targets["Thigh"+side]=Quaternion((1,0,0),thigh)
        targets["Shin"+side]=Quaternion((1,0,0),shin)
        targets["Foot"+side]=Quaternion()
        # Elbows clear the armrests before the hips settle. Palms converge
        # above the lap below the table edge. Keep handheld items attached.
        lift=min(1,ease+tilt*.85)
        targets["UpperArm"+side]=rot("X",walking_swing-24*lift-breath)
        targets["Forearm"+side]=rot("Z",-sign*36*lift)@rot("X",walking_swing-50*lift-(8 if walking else 0)-breath)
        targets["Hand"+side]=rot("Z",-sign*48*lift)@rot("X",walking_swing-45*lift-breath)
    identity=Quaternion()
    for b in obj.pose.bones:
        rest_rot=b.bone.matrix_local.to_quaternion()
        parent_rot=targets[b.parent.name] if b.parent else identity
        q=rest_rot.inverted()@parent_rot.inverted()@targets[b.name]@rest_rot
        if q.w<0:q.negate()
        b.rotation_mode="QUATERNION"
        b.rotation_quaternion=q
        b.keyframe_insert("rotation_quaternion",frame=frame,group=b.name)
        if b.name=="Pelvis":
            b.location=rest_rot.inverted()@Vector((0,y*.5,(z-HIP)*.5))
            b.keyframe_insert("location",frame=frame,group=b.name)

def animate(obj):
    anim=obj.animation_data_create()
    if not CLIPS:
        for name,count in RANGE.items():
            action=bpy.data.actions.new(name)
            anim.action=action
            for frame in range(count+1):
                frame_pose(obj,name,frame/count,frame)
            CLIPS[name]=action
            anim.action=None
    for name,action in CLIPS.items():
        tr=anim.nla_tracks.new()
        tr.name=name
        tr.strips.new(name,0,action)
        tr.mute=True
    anim.action=CLIPS["Idle"]
    bpy.context.scene.frame_set(0)
