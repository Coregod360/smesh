@tool
class_name SmeshMaterials
extends RefCounted

## Assign `material` to the given faces: find-or-append it in the palette, then
## point each face's material_slot at that palette index. Mutates `data`.
## Slot 0 is reserved as the null "no material" default (faces start there), so
## real materials always live at index 1+ and a first assignment only affects
## the chosen faces rather than every face still on the default slot.
static func assign_material(data: SmeshMeshData, faces: PackedInt32Array, material: Material) -> void:
    if data.materials.is_empty():
        data.materials.append(null)   # slot 0 = no material
    var slot := data.materials.find(material)
    if slot == -1:
        data.materials.append(material)
        slot = data.materials.size() - 1
    for f in faces:
        data.face_material_slot[f] = slot
