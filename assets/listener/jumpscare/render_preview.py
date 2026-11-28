"""Resume frames 1-79 from the first missing PNG; skip fully rendered previews."""
import bpy, os, sys
O=os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0,O)
from render_device import configure_cycles
bpy.ops.wm.open_mainfile(filepath=O+'/Listener_Jumpscare.blend')
s=bpy.context.scene
prefs=bpy.context.preferences.addons['cycles'].preferences
configure_cycles(s,prefs,bpy.context)
editor=s.sequence_editor or s.sequence_editor_create()
strips=list(editor.strips)
if not any(strip.type=='SOUND' for strip in strips):
 channel=max((strip.channel for strip in strips),default=0)+1
 editor.strips.new_sound('CC0 jumpscare mix',O+'/Jumpscare_Audio.wav',channel=channel,frame_start=1)
bpy.ops.file.pack_all()
s.frame_set(38);s.render.filepath=O+'/frames/'
bpy.ops.wm.save_as_mainfile(filepath=O+'/Listener_Jumpscare.blend')
s.frame_start=1;s.frame_end=79
start=s.frame_start
while start<=s.frame_end and os.path.exists(O+'/frames/%04d.png'%start):start+=1
if start<=s.frame_end:
 s.frame_start=start
 bpy.ops.render.render(animation=True)
else:
 print('JUMPSCARE_RENDER: All preview frames already exist.')
