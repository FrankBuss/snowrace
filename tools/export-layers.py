#!/usr/bin/env python3
# GIMP 3 plug-in: File > Export Layers as PNG
#
# Exports every top-level layer of the current image as its own PNG,
# named after the layer, into a folder named after the .xcf file
# (track.xcf -> track/road.png, track/grass.png, ...).
# Every PNG has the full canvas size, so all layers line up in Godot.
# Layer groups are exported as one merged PNG. Hidden layers are exported too.
# The open image itself is not changed.
#
# Installation (Linux, GIMP 3.0):
#
#   GIMP 3 only loads a Python plug-in if it is in its own folder inside
#   the plug-ins folder, the file name (without .py) is the same as the
#   folder name, and the file is executable:
#
#     mkdir -p ~/.config/GIMP/3.0/plug-ins/export-layers-png
#     cp tools/export-layers.py ~/.config/GIMP/3.0/plug-ins/export-layers-png/export-layers-png.py
#     chmod +x ~/.config/GIMP/3.0/plug-ins/export-layers-png/export-layers-png.py
#
#   Then restart GIMP. The command is at File > Export Layers as PNG.
#   Flatpak GIMP uses ~/.var/app/org.gimp.GIMP/config/GIMP/3.0/plug-ins instead.
#   GIMP shows the folders it searches under
#   Edit > Preferences > Folders > Plug-ins.
#
#   Check that GIMP found it (should print True):
#     gimp-console -i --batch-interpreter python-fu-eval \
#       -b "print(Gimp.get_pdb().procedure_exists('python-fu-export-layers-png'))" --quit

import os
import re
import sys

import gi
gi.require_version("Gimp", "3.0")
from gi.repository import Gimp, Gio, GLib

PROC_NAME = "python-fu-export-layers-png"


def safe_filename(name):
    # replace characters that are not allowed in file names
    name = re.sub(r'[\\/:*?"<>|]', "_", name).strip()
    return name or "layer"


def fail(procedure, msg):
    Gimp.message(msg)
    return procedure.new_return_values(Gimp.PDBStatusType.EXECUTION_ERROR, GLib.Error(msg))


def export_layers(procedure, run_mode, image, drawables, config, run_data):
    xcf_file = image.get_file()
    if xcf_file is None or xcf_file.get_path() is None:
        return fail(procedure, "Save the image as .xcf first. The PNGs are written next to it.")

    # track.xcf -> folder "track" next to it
    xcf_path = xcf_file.get_path()
    out_dir = os.path.splitext(xcf_path)[0]
    try:
        os.makedirs(out_dir, exist_ok=True)
    except OSError as e:
        return fail(procedure, "Could not create folder %s: %s" % (out_dir, e))

    names = [layer.get_name() for layer in image.get_layers()]
    used = set()
    exported = []

    for index, name in enumerate(names):
        # unique file name, in case two layers have the same name
        base = safe_filename(name)
        file_name = base
        n = 2
        while file_name.lower() in used:
            file_name = "%s_%d" % (base, n)
            n += 1
        used.add(file_name.lower())

        # work on a copy, keep only this layer
        dup = image.duplicate()
        layers = dup.get_layers()
        target = layers[index]
        for other in layers:
            if other is not target:
                dup.remove_layer(other)

        target.set_visible(True)
        if target.is_group():
            target = target.merge()
        target.resize_to_image_size()  # full canvas size, so all PNGs line up

        path = os.path.join(out_dir, file_name + ".png")
        ok = Gimp.file_save(Gimp.RunMode.NONINTERACTIVE, dup, Gio.File.new_for_path(path), None)
        dup.delete()
        if not ok:
            return fail(procedure, "Could not export " + path)
        exported.append(file_name + ".png")

    Gimp.message("Exported %d layers to %s:\n%s" % (len(exported), out_dir, "\n".join(exported)))
    return procedure.new_return_values(Gimp.PDBStatusType.SUCCESS, GLib.Error())


class ExportLayersPng(Gimp.PlugIn):
    def do_query_procedures(self):
        return [PROC_NAME]

    def do_set_i18n(self, name):
        return False  # no translations, avoids the "catalog directory" warning

    def do_create_procedure(self, name):
        procedure = Gimp.ImageProcedure.new(self, name, Gimp.PDBProcType.PLUGIN, export_layers, None)
        procedure.set_image_types("*")
        # usable no matter how many layers are selected
        procedure.set_sensitivity_mask(
            Gimp.ProcedureSensitivityMask.DRAWABLE
            | Gimp.ProcedureSensitivityMask.DRAWABLES
            | Gimp.ProcedureSensitivityMask.NO_DRAWABLES
        )
        procedure.set_menu_label("Export Layers as PNG")
        procedure.add_menu_path("<Image>/File/")
        procedure.set_documentation(
            "Export each layer as a PNG",
            "Exports every top-level layer as a canvas-sized PNG named after the layer, "
            "into a folder named after the saved .xcf file.",
            name,
        )
        procedure.set_attribution("", "", "2026")
        return procedure


Gimp.main(ExportLayersPng.__gtype__, sys.argv)
