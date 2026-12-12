"""Assemble the Godot frame sequence using Blender's built-in video encoder."""
from pathlib import Path
import bpy
assert bpy.app.background and not bpy.data.filepath
frames=Path("run/models/reel").resolve()
files=[frames/("%04d.png"%i) for i in range(504)]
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
r.fps=24
r.resolution_x=1280
r.resolution_y=800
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
r.filepath=str(Path("release/RRO-Seating.mp4").resolve())
bpy.ops.render.render(animation=True)
