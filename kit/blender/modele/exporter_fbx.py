# exporter_fbx.py : export FBX (ou GLB de secours) d'objets nommés, réglé pour l'Importer de Roblox Studio.
#
# Exécution par Claude (MCP Blender, outil execute_blender_code) :
#   import runpy, json
#   m = runpy.run_path(r"<RACINE_PANEL>/kit/blender/modele/exporter_fbx.py")
#   print(json.dumps(m["exporter_fbx"](["Caisse"], r"<RACINE_PANEL>/jeux/<Jeu>/assets/Caisse.fbx"), ensure_ascii=False))
# Repli si runpy est refusé : coller tout ce fichier puis l'appel dans le même code.
#
# Prérequis : Blender 5.2 avec l'add-on io_scene_fbx (intégré), objets nettoyés (nettoyer.nettoyer_tout),
# Unit System = None. Aucune dépendance à la sélection : les objets passent par une collection temporaire
# (propriété « collection » de l'opérateur, io_scene_fbx/__init__.py L339). Ensuite dans Studio : File > Import
# (seul clic manuel), voir .claude/skills/modele-3d-blender/SKILL.md.

import os
import time

import bpy
from mathutils import Vector

TRIANGLES_MAX = 20000  # [art/modeling/specifications.md] par mesh


def _objets(noms):
    if isinstance(noms, str):
        noms = [noms]
    if not noms:
        raise ValueError("Donner une liste explicite de noms d'objets")
    objets = []
    for nom in noms:
        obj = bpy.data.objects.get(nom)
        if obj is None:
            raise ValueError("Objet introuvable : " + str(nom))
        objets.append(obj)
    return objets


def _chemin(chemin, extension, ecraser):
    chemin = os.path.abspath(bpy.path.abspath(chemin))
    if not chemin.lower().endswith(extension):
        raise ValueError(f"Le chemin doit finir par {extension} : {chemin}")
    if os.path.exists(chemin) and not ecraser:
        raise ValueError("Fichier existant (ecraser=False) : " + chemin)
    os.makedirs(os.path.dirname(chemin), exist_ok=True)
    return chemin


def _triangles(objets):
    depsgraph = bpy.context.evaluated_depsgraph_get()
    comptes = {}
    for obj in objets:
        if obj.type != "MESH":
            continue
        evalue = obj.evaluated_get(depsgraph)
        me = evalue.to_mesh()
        try:
            me.calc_loop_triangles()
            comptes[obj.name] = len(me.loop_triangles)
        finally:
            evalue.to_mesh_clear()
    return comptes


def _a_une_normal_map(objets):
    for obj in objets:
        for slot in getattr(obj, "material_slots", []):
            mat = slot.material
            if mat and mat.node_tree and any(n.bl_idname == "ShaderNodeNormalMap" for n in mat.node_tree.nodes):
                return True
    return False


def _boite_groupe(objets):
    coins = []
    for obj in objets:
        coins.extend(obj.matrix_world @ Vector(c) for c in obj.bound_box)
    mini = Vector((min(c.x for c in coins), min(c.y for c in coins), min(c.z for c in coins)))
    maxi = Vector((max(c.x for c in coins), max(c.y for c in coins), max(c.z for c in coins)))
    return mini, maxi


class _Preparation:
    """Collection temporaire + recentrage facultatif, annulés dans tous les cas (with)."""

    def __init__(self, objets, recentrer):
        self.objets = objets
        self.recentrer = recentrer
        self.collection = None
        self.matrices = []
        self.decalage = Vector((0.0, 0.0, 0.0))

    def __enter__(self):
        self.collection = bpy.data.collections.new("Kit_Export_" + str(int(time.time() * 1000)))
        for obj in self.objets:
            self.collection.objects.link(obj)
        if self.recentrer:
            # Base du groupe au centre en X/Y et au sol en Z ramenée à l'origine : avec « Set Pivot to Scene
            # Origin » (importer.md, activé par défaut) le pivot du Model tombe à sa base.
            mini, maxi = _boite_groupe(self.objets)
            self.decalage = Vector(((mini.x + maxi.x) / 2, (mini.y + maxi.y) / 2, mini.z))
            noms = {o.name for o in self.objets}
            for obj in self.objets:
                if obj.parent is None or obj.parent.name not in noms:
                    self.matrices.append((obj, obj.matrix_world.copy()))
                    m = obj.matrix_world.copy()
                    m.translation = m.translation - self.decalage
                    obj.matrix_world = m
        return self

    def __exit__(self, *_):
        for obj, matrice in self.matrices:
            obj.matrix_world = matrice
        if self.collection is not None:
            bpy.data.collections.remove(self.collection)
        return False


def exporter_fbx(noms, chemin, recentrer=True, tangentes=None, animation=False, armatures=False, ecraser=True,
                 axe_avant="Z"):
    """Exporte les objets nommés en FBX pour Roblox. Renvoie un rapport (chemin, taille, triangles, réglages).
    tangentes=None : activées si un matériau contient un nœud Normal Map (NormalMap exige des tangentes,
    art/modeling/surface-appearance.md). animation/armatures : rig + animation (skill animation-roblox).
    axe_avant : 'Z' (doc Roblox) ; si screen_capture montre l'objet de dos dans Studio, réexporter avec '-Z'."""
    if axe_avant not in ("X", "Y", "Z", "-X", "-Y", "-Z"):
        raise ValueError("axe_avant : X, Y, Z, -X, -Y ou -Z")
    objets = _objets(noms)
    chemin = _chemin(chemin, ".fbx", ecraser)
    triangles = _triangles(objets)
    trop = {n: t for n, t in triangles.items() if t > TRIANGLES_MAX}
    if trop:
        raise ValueError(f"Plus de {TRIANGLES_MAX} triangles par mesh (refusé à l'import) : {trop}. Décimer (nettoyer.decimer).")
    if tangentes is None:
        tangentes = _a_une_normal_map(objets)
    types = {"MESH", "ARMATURE"} if armatures else {"MESH"}
    reglages = dict(
        filepath=chemin,
        use_selection=False,
        use_visible=False,
        use_active_collection=False,
        object_types=types,  # pas de caméra ni de lumière dans le Model importé
        global_scale=1.0,  # [art/blender.md, Adjust scale] autres échelles laissées à 1.0
        apply_unit_scale=True,
        # [art/blender.md, Export settings] Apply Scalings = FBX Unit Scale : géométrie en unités Blender,
        # UnitScaleFactor = 100 (export_fbx_bin.py L3542-3552) -> 1 unité Blender = 1 stud.
        apply_scale_options="FBX_SCALE_UNITS",
        axis_forward=axe_avant,  # [art/blender.md] Forward = Z Forward
        axis_up="Y",  # [art/blender.md] Up = Y Up
        use_space_transform=True,  # défaut : conversion d'axes appliquée aux objets
        bake_space_transform=False,  # expérimental dans l'add-on
        use_mesh_modifiers=True,  # le mesh exporté = celui compté par inspecter.py (objet évalué)
        mesh_smooth_type="OFF",  # défaut « Normals Only » : les normales (plates ou lisses) suffisent à Studio
        use_triangles=True,  # [art/modeling/specifications.md] pas de n-gons ; triangulation maîtrisée ici
        use_tspace=bool(tangentes),  # exige tris/quads : garanti par use_triangles
        colors_type="SRGB",  # vertex colors en sRGB, lues par l'Importer (studio/importer.md)
        prioritize_active_color=True,  # l'attribut couleur actif sort en premier
        use_custom_props=False,
        add_leaf_bones=False,  # [art/modeling/export-requirements.md] Add Leaf Bones désactivé
        bake_anim=bool(animation),  # [export-requirements.md] uniquement pour du contenu animé
        path_mode="COPY",  # [export-requirements.md] Path Mode = Copy + Embed Textures
        embed_textures=True,
        batch_mode="OFF",
    )
    with _Preparation(objets, recentrer) as prep:
        reglages["collection"] = prep.collection.name
        resultat = bpy.ops.export_scene.fbx(**reglages)
        decalage = list(prep.decalage)
    if "FINISHED" not in resultat:
        raise RuntimeError(f"Export FBX non terminé : {resultat}")
    return {
        "chemin": chemin,
        "octets": os.path.getsize(chemin),
        "objets": [o.name for o in objets],
        "triangles": triangles,
        "recentrage_temporaire": [round(c, 4) for c in decalage],
        "tangentes": bool(tangentes),
        "axe_avant": axe_avant,
        "reglages_studio": "File > Import ; World Forward = Front, World Up = Top, Scale Unit = Stud",
    }


def exporter_glb(noms, chemin, recentrer=True, tangentes=None, ecraser=True):
    """Profil de secours glTF binaire (pas de réglage d'échelle requis, art/blender.md). L'orientation de
    l'avant est à contrôler par screen_capture dans Studio (non documentée pour le glTF)."""
    objets = _objets(noms)
    chemin = _chemin(chemin, ".glb", ecraser)
    triangles = _triangles(objets)
    trop = {n: t for n, t in triangles.items() if t > TRIANGLES_MAX}
    if trop:
        raise ValueError(f"Plus de {TRIANGLES_MAX} triangles par mesh : {trop}")
    if tangentes is None:
        tangentes = _a_une_normal_map(objets)
    with _Preparation(objets, recentrer) as prep:
        try:
            resultat = bpy.ops.export_scene.gltf(
                filepath=chemin,
                export_format="GLB",
                use_selection=False,
                collection=prep.collection.name,
                export_apply=True,  # modificateurs appliqués (défaut False)
                export_yup=True,
                export_normals=True,
                export_texcoords=True,
                export_tangents=bool(tangentes),
                export_vertex_color="ACTIVE",  # défaut 'MATERIAL' : seulement si le matériau l'utilise
                export_animations=False,
            )
        except (AttributeError, RuntimeError, TypeError) as erreur:
            raise RuntimeError("Export glTF impossible (add-on io_scene_gltf2 actif ?) : " + str(erreur)) from erreur
    if "FINISHED" not in resultat:
        raise RuntimeError(f"Export GLB non terminé : {resultat}")
    return {"chemin": chemin, "octets": os.path.getsize(chemin), "objets": [o.name for o in objets], "triangles": triangles}
