"""Assemble the Godot frame sequence using Blender's built-in video encoder."""
from pathlib import Path
import sys
import bpy
assert bpy.app.background and not bpy.data.filepath
walk="--walk" in sys.argv
frames=Path("run/models/walk" if walk else "run/models/reel").resolve()
files=([frames/("%03d.png"%(start+i%32)) for start in (0,32) for i in range(128)]
       if walk else [frames/("%04d.png"%i) for i in range(504)])
assert all(p.exists() for p in files)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
seq=sc.sequence_editor_create()
clip=seq.strips.new_image("RRO Studio",str(files[0]),1,1)
for f in files[1:]:clip.elements.append(f.name)
clip.frame_final_duration=len(files)
sc.frame_start=1
sc.frame_end=len(files)
sc.view_settings.view_transform="Standard"
r=sc.render
r.fps=30 if walk else 24
r.fps_base=30/(32*110/120) if walk else 1
r.resolution_x=1096 if walk else 1280
r.resolution_y=750 if walk else 800
r.resolution_percentage=100
r.use_sequencer=True
r.image_settings.media_type="VIDEO"
r.image_settings.file_format="FFMPEG"
r.ffmpeg.format="MPEG4"
r.ffmpeg.codec="H264"
r.ffmpeg.constant_rate_factor="HIGH"
r.ffmpeg.ffmpeg_preset="REALTIME"
r.ffmpeg.audio_codec="NONE"
r.use_file_extension=False
r.filepath=str(Path("artwork/review/walk.mp4" if walk else "release/RRO-Seating.mp4").resolve())
bpy.ops.render.render(animation=True)
