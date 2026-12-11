import os, sys
import gi
gi.require_version('Gtk','4.0');gi.require_version('Gdk','4.0')
from gi.repository import Gtk,Gdk,Gio
role=sys.argv[1]
app=Gtk.Application(application_id='org.hics.Dnd'+role.title(), flags=Gio.ApplicationFlags.NON_UNIQUE)
def activate(app):
 window=Gtk.ApplicationWindow(application=app,title='DnD '+role);window.set_default_size(360,300)
 label=Gtk.Label(label='Drag source' if role=='source' else 'Drop target');window.set_child(label)
 if role=='source':
  drag=Gtk.DragSource();drag.set_actions(Gdk.DragAction.COPY)
  def prepare(*args):
   print('PREPARE',flush=True)
   return Gdk.ContentProvider.new_for_value(Gdk.FileList.new_from_list([Gio.File.new_for_path(os.environ['HICS_DND_TEST_PATH'])]))
  drag.connect('prepare',prepare);label.add_controller(drag)
 else:
  drop=Gtk.DropTarget.new(Gdk.FileList,Gdk.DragAction.COPY)
  def dropped(controller,value,x,y):
   print('DROP',','.join(file.get_path() for file in value.get_files()),flush=True);return True
  drop.connect('drop',dropped);label.add_controller(drop)
 window.present()
app.connect('activate',activate);app.run([])
