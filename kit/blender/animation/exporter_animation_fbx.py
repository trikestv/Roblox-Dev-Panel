# exporter_animation_fbx.py : export FBX d'une animation d'armature avec les réglages exigés par Roblox, pour
# l'importer dans l'Animation Editor de Studio (chemin de secours : le chemin sans clic est
# poser_cles.extraire_definition → Sequence.DepuisTable).
#
# Exécution par Claude (MCP Blender, outil execute_blender_code) :
#   import runpy, json
#   m = runpy.run_path(r"<RACINE_PANEL>/kit/blender/animation/exporter_animation_fbx.py")
#   print(json.dumps(m["exporter_animation"](r"<RACINE_PANEL>/jeux/<Jeu>/assets/Salut.fbx", "RigR15", "Salut"),
#                    ensure_ascii=False, indent=1))
#   m["verifier_animation"]("RigR15", "Salut")   # contrôles seuls, sans écrire de fichier
# Repli si runpy est refusé : coller tout ce fichier puis l'appel dans le même code.
#
# Prérequis : Blender 5.2, add-on io_scene_fbx actif (intégré), armature aux os nommés comme les parties R15,
# une seule action assignée. Ne change que la sélection, l'action/slot assignés et la plage d'images de la scène.
#
# Réglages [avatar/emotes/export.md#blender-export-settings, art/blender.md, io_scene_fbx/__init__.py] :
# Apply Scalings = FBX Units Scale, Add Leaf Bones off, Bake Animation on, NLA Strips / All Actions / Force
# Start-End Keying off, Simplify 0, Custom Properties, Path Mode Copy + Embed Textures, axes -Z avant / Y haut
# (défauts : un perso tourné vers -Y dans Blender regarde +Z dans le fichier, comme l'exige Roblox).
# Les marqueurs Blender ne sont pas exportés : les remettre dans Studio avec Sequence.AjouterMarqueurs.
#
# Import dans Studio (MANUEL, aucune API sans dialogue) : Avatar > Clip Editor (Animation Editor), sélectionner le
# rig R15, nommer, Create ; menu ⋯ > Import > From File (ou From FBX Animation) > choisir le .fbx ; Import
# Settings : root pose source = Imported Rig ; Import. Puis ⋯ > Save (clip dans ServerStorage.RBX_ANIMSAVES).

import math
import os

import bpy

EPS = 1e-4


def _armature(nom):
    obj = bpy.data.objects.get(nom)
    if obj is None:
        raise ValueError("Armature introuvable : " + str(nom))
    if obj.type != "ARMATURE":
        raise ValueError(f"{nom} est de type {obj.type}, ARMATURE attendu")
    return obj


def _assigner(obj, nom_action):
    adt = obj.animation_data or obj.animation_data_create()
    if nom_action:
        action = bpy.data.actions.get(nom_action)
        if action is None:
            raise ValueError("Action introuvable : " + nom_action)
        adt.action = action
    action = adt.action
    if action is None:
        raise ValueError("Aucune action assignée à " + obj.name)
    if adt.action_slot is None:
        slots = list(adt.action_suitable_slots)
        if not slots:
            raise ValueError(f"Action {action.name} sans slot compatible avec {obj.name}")
        adt.action_slot = slots[0]
    return adt, action


def _fcurves(action, slot):
    for layer in action.layers:
        for strip in layer.strips:
            cb = strip.channelbag(slot)
            if cb is not None:
                yield from cb.fcurves


def verifier_animation(nom_armature, nom_action=None):
    """Contrôles Roblox sans export. Renvoie {action, plage, avertissements, bloquants}."""
    obj = _armature(nom_armature)
    adt, action = _assigner(obj, nom_action)
    scene = bpy.context.scene
    avertissements, bloquants = [], []

    if action.use_frame_range:
        debut, fin = action.frame_range
    else:
        debut, fin = action.curve_frame_range
    if fin - debut < 1:
        bloquants.append("Action sans durée (moins d'une image)")

    noms_os = {b.name for b in obj.data.bones}
    for requis in ("LowerTorso", "UpperTorso", "Head"):
        if requis not in noms_os:
            avertissements.append(f"Os {requis} absent : les noms d'os doivent être ceux des parties R15")
    if any(n.lower().endswith("_end") for n in noms_os):
        avertissements.append("Os de feuille (_end) présents (vestiges d'un import FBX) : Roblox les ignore au mieux")

    autres = [a.name for a in bpy.data.actions if a != action and a.users > 0 and not a.use_fake_user]
    if autres:
        avertissements.append("Autres actions utilisées dans le fichier (seule l'action assignée est exportée) : "
                              + ", ".join(autres))
    if adt.nla_tracks and len(adt.nla_tracks) > 0:
        avertissements.append("Pistes NLA présentes : ignorées (bake_anim_use_nla_strips=False)")

    # Animation « sur place » : pas de translation horizontale du bassin (spec Roblox).
    for fc in _fcurves(action, adt.action_slot):
        if fc.data_path.endswith(".location") and '"LowerTorso"' in fc.data_path:
            valeurs = [k.co[1] for k in fc.keyframe_points]
            if valeurs and max(valeurs) - min(valeurs) > 0.05 and fc.array_index in (0, 2):
                avertissements.append("LowerTorso bouge sur l'axe local " + "XYZ"[fc.array_index]
                                      + " : vérifier que l'animation reste sur place")
    rot = obj.matrix_basis.to_euler()
    if any(abs(a) > EPS for a in rot) or any(abs(s - 1.0) > EPS for s in obj.scale):
        avertissements.append("Rotation/échelle de l'armature non appliquées (Roblox : rotation 0, échelle 1). "
                              "Ne pas appliquer sur un rig déjà animé sans vérifier le résultat")
    if scene.unit_settings.system != "NONE":
        avertissements.append(f"Unit System = {scene.unit_settings.system} (conseillé : None, 1 unité = 1 stud)")
    fps = scene.render.fps / scene.render.fps_base
    if abs(fps - 30) > 0.01:
        avertissements.append(f"Scène à {fps:.2f} images/s (Animation Editor : 30 par défaut)")

    return {
        "action": action.name,
        "plage": [debut, fin],
        "duree_s": round((fin - debut) / fps, 4) if fps > 0 else None,
        "avertissements": avertissements,
        "bloquants": bloquants,
    }


def exporter_animation(chemin, nom_armature, nom_action=None, inclure_meshes=False, ecraser=True):
    """Écrit le .fbx (dossiers créés au besoin). inclure_meshes : ajoute les meshes enfants de l'armature."""
    obj = _armature(nom_armature)
    controle = verifier_animation(nom_armature, nom_action)
    if controle["bloquants"]:
        raise ValueError("Export impossible : " + " ; ".join(controle["bloquants"]))
    chemin = os.path.abspath(bpy.path.abspath(chemin))
    if not chemin.lower().endswith(".fbx"):
        chemin += ".fbx"
    if os.path.exists(chemin) and not ecraser:
        raise ValueError("Fichier déjà présent : " + chemin)
    os.makedirs(os.path.dirname(chemin), exist_ok=True)

    scene = bpy.context.scene
    debut, fin = controle["plage"]
    scene.frame_start = int(math.floor(debut))
    scene.frame_end = int(math.ceil(fin))

    if bpy.context.object is not None and bpy.context.object.mode != "OBJECT":
        with bpy.context.temp_override(active_object=bpy.context.object, object=bpy.context.object):
            bpy.ops.object.mode_set(mode="OBJECT")
    selection = [obj]
    if inclure_meshes:
        selection += [o for o in obj.children_recursive if o.type == "MESH"]
    for o in bpy.context.view_layer.objects:
        o.select_set(o in selection)
    bpy.context.view_layer.objects.active = obj
    types = {"ARMATURE", "MESH"} if inclure_meshes else {"ARMATURE"}

    with bpy.context.temp_override(active_object=obj, object=obj, selected_objects=selection):
        resultat = bpy.ops.export_scene.fbx(
            filepath=chemin,
            check_existing=False,
            use_selection=True,
            use_visible=False,
            use_active_collection=False,
            object_types=types,
            use_custom_props=True,
            global_scale=1.0,
            apply_unit_scale=True,
            apply_scale_options="FBX_SCALE_UNITS",
            use_space_transform=True,
            bake_space_transform=False,
            axis_forward="-Z",
            axis_up="Y",
            use_mesh_modifiers=True,
            add_leaf_bones=False,
            primary_bone_axis="Y",
            secondary_bone_axis="X",
            use_armature_deform_only=False,
            armature_nodetype="NULL",
            bake_anim=True,
            bake_anim_use_all_bones=True,
            bake_anim_use_nla_strips=False,
            bake_anim_use_all_actions=False,
            bake_anim_force_startend_keying=False,
            bake_anim_step=1.0,
            bake_anim_simplify_factor=0.0,
            path_mode="COPY",
            embed_textures=True,
            batch_mode="OFF",
        )
    if "FINISHED" not in resultat:
        raise RuntimeError("Export FBX échoué : " + str(resultat))
    return {
        "fichier": chemin,
        "taille_octets": os.path.getsize(chemin),
        "action": controle["action"],
        "images": [scene.frame_start, scene.frame_end],
        "objets": [o.name for o in selection],
        "avertissements": controle["avertissements"],
        "etape_manuelle": "Studio : Avatar > Clip Editor, rig R15 sélectionné, ⋯ > Import > From File > ce .fbx "
                          "(root pose source = Imported Rig) > Import, puis ⋯ > Save",
    }
