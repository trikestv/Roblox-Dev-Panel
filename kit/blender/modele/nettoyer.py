# nettoyer.py : préparation des meshes Blender pour Roblox (transformations, sommets, normales, origine, noms,
# matériaux, modificateurs, décimation). Chaque fonction prend des noms d'objets explicites et renvoie un rapport.
#
# Exécution par Claude (MCP Blender, outil execute_blender_code) :
#   import runpy, json
#   m = runpy.run_path(r"<RACINE_PANEL>/kit/blender/modele/nettoyer.py")
#   print(json.dumps(m["nettoyer_tout"](["Caisse"]), ensure_ascii=False, indent=1))
# Repli si runpy est refusé : coller tout ce fichier puis l'appel dans le même code.
#
# Prérequis : Blender 5.2. Tout passe par l'API data et bmesh (pas d'opérateur, donc pas de dépendance au contexte
# UI), sauf la sortie du mode Édition (bpy.ops.object.mode_set sous context.temp_override).
# Convention : 1 unité Blender = 1 stud, origine en bas au centre = pivot Roblox (Use Imported Pivot, importer.md).

import re
import unicodedata

import bmesh
import bpy
from mathutils import Matrix, Vector

EPS = 1e-6


# --- Utilitaires -----------------------------------------------------------------------------------------------


def _objet(nom, type_attendu="MESH"):
    obj = bpy.data.objects.get(nom)
    if obj is None:
        raise ValueError("Objet introuvable : " + str(nom))
    if type_attendu and obj.type != type_attendu:
        raise ValueError(f"{nom} est de type {obj.type}, {type_attendu} attendu")
    return obj


def _liste(noms):
    if isinstance(noms, str):
        return [noms]
    if not noms:
        raise ValueError("Donner une liste explicite de noms d'objets")
    return list(noms)


def _sortir_mode_edition(obj):
    """Les données d'un objet en mode Édition vivent dans un BMesh d'édition : on repasse en mode Objet."""
    if obj.mode == "OBJECT":
        return False
    with bpy.context.temp_override(active_object=obj, object=obj, selected_objects=[obj]):
        bpy.ops.object.mode_set(mode="OBJECT")
    return True


def _mesh_modifiable(obj, rapport):
    """Renvoie le mesh de l'objet, copié s'il est partagé (sinon on modifierait les autres utilisateurs)."""
    if _sortir_mode_edition(obj):
        rapport.setdefault("notes", []).append(obj.name + " : sorti du mode Édition")
    if obj.data.users > 1:
        obj.data = obj.data.copy()
        rapport.setdefault("notes", []).append(obj.name + " : mesh partagé copié (single user)")
    return obj.data


def _actualiser():
    """Recalcule matrix_world. Écrire matrix_basis ou location ne change que loc/rot/scale (BKE_object_apply_mat4) :
    matrix_world garde l'ancienne valeur jusqu'à l'évaluation du depsgraph (rna_object.cc,
    rna_Object_matrix_basis_set / rna_Object_matrix_world_get). Le relire avant donne une matrice périmée."""
    bpy.context.view_layer.update()


def _memoriser_enfants(obj):
    return [(enfant, enfant.matrix_world.copy()) for enfant in obj.children]


def _restaurer_enfants(memoire):
    for enfant, matrice in memoire:
        enfant.matrix_world = matrice


def _avec_bmesh(me, fonction):
    bm = bmesh.new()
    try:
        bm.from_mesh(me)
        resultat = fonction(bm)
        bm.to_mesh(me)
        me.update()
        return resultat
    finally:
        bm.free()


# --- Scène -------------------------------------------------------------------------------------------------------


def configurer_scene():
    """Unités compatibles studs [art/blender.md, Configure units] : Unit System None, rotation en degrés."""
    unites = bpy.context.scene.unit_settings
    avant = {"systeme": unites.system, "echelle": unites.scale_length, "rotation": unites.system_rotation}
    unites.system = "NONE"
    unites.system_rotation = "DEGREES"
    unites.scale_length = 1.0
    return {"avant": avant, "apres": {"systeme": "NONE", "echelle": 1.0, "rotation": "DEGREES"}}


# --- Transformations ---------------------------------------------------------------------------------------------


def appliquer_transformations(noms, position=False, rotation=True, echelle=True):
    """Applique rotation/échelle (et position si demandé) dans le mesh, comme Ctrl+A, sans opérateur.
    Les enfants gardent leur place dans le monde. Une rotation seule avec une échelle non uniforme est refusée
    (non représentable) : appliquer rotation et échelle ensemble."""
    rapport = {"objets": []}
    for nom in _liste(noms):
        obj = _objet(nom)
        me = _mesh_modifiable(obj, rapport)
        loc, rot, sca = obj.matrix_basis.decompose()
        uniforme = abs(sca[0] - sca[1]) < EPS and abs(sca[1] - sca[2]) < EPS
        if rotation and not echelle and not uniforme:
            raise ValueError(nom + " : échelle non uniforme, appliquer rotation et échelle ensemble")
        if position and not (rotation and echelle):
            raise ValueError(nom + " : appliquer la position exige rotation=True et echelle=True")
        matrice_t = Matrix.Translation(loc)
        matrice_r = rot.to_matrix().to_4x4()
        matrice_s = Matrix.Diagonal((sca[0], sca[1], sca[2], 1.0))
        # Rotation seule : l'échelle restante est uniforme, donc T·R·S = T·S·R et le résultat reste exact.
        a_appliquer = Matrix.Identity(4)
        if position:
            a_appliquer = matrice_t @ a_appliquer
        if rotation:
            a_appliquer = a_appliquer @ matrice_r
        if echelle:
            a_appliquer = a_appliquer @ matrice_s
        _actualiser()  # matrix_world des enfants à jour avant de les mémoriser
        enfants = _memoriser_enfants(obj)
        me.transform(a_appliquer, shape_keys=True)
        inverse = a_appliquer.determinant() < 0
        if inverse:
            me.flip_normals()  # Mesh.transform inverse les normales si la matrice est négative (rna_mesh_api.cc)
        nouvelle_loc = Vector((0.0, 0.0, 0.0)) if position else loc
        nouvelle_rot = rot.copy()
        if rotation:
            nouvelle_rot.identity()
        nouvelle_sca = Vector((1.0, 1.0, 1.0)) if echelle else sca
        obj.matrix_basis = Matrix.LocRotScale(nouvelle_loc, nouvelle_rot, nouvelle_sca)
        _actualiser()  # matrix_world du parent à jour : la restauration des enfants et les étapes suivantes le lisent
        _restaurer_enfants(enfants)
        rapport["objets"].append({"nom": obj.name, "normales_retournees": inverse})
    return rapport


def definir_origine(noms, mode="BASE", placer_a_zero=False):
    """Déplace l'origine sans bouger la géométrie dans le monde.
    mode : 'BASE' (bas de la boîte, centre en X/Y : pivot Roblox), 'CENTRE' (centre de la boîte), 'MONDE' (0,0,0).
    placer_a_zero : met ensuite l'objet (sans parent) à l'origine du monde, comme l'attend l'Importer."""
    if mode not in ("BASE", "CENTRE", "MONDE"):
        raise ValueError("mode : 'BASE', 'CENTRE' ou 'MONDE'")
    rapport = {"objets": []}
    for nom in _liste(noms):
        obj = _objet(nom)
        me = _mesh_modifiable(obj, rapport)
        if len(me.vertices) == 0:
            rapport["objets"].append({"nom": obj.name, "ignore": "mesh vide"})
            continue
        _actualiser()  # matrix_world à jour (mode MONDE, enfants), même juste après appliquer_transformations
        if mode == "MONDE":
            point = obj.matrix_world.inverted() @ Vector((0.0, 0.0, 0.0))
        else:
            xs = [v.co.x for v in me.vertices]
            ys = [v.co.y for v in me.vertices]
            zs = [v.co.z for v in me.vertices]
            centre = Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, (min(zs) + max(zs)) / 2))
            point = Vector((centre.x, centre.y, min(zs))) if mode == "BASE" else centre
        enfants = _memoriser_enfants(obj)
        me.transform(Matrix.Translation(-point), shape_keys=True)
        # Repère local (matrix_world = parent @ parentinv @ matrix_basis) : décalage exact, sans relire matrix_world.
        obj.matrix_basis = obj.matrix_basis @ Matrix.Translation(point)
        if placer_a_zero and obj.parent is None:
            obj.location = (0.0, 0.0, 0.0)
        _actualiser()
        _restaurer_enfants(enfants)
        notes = []
        _, rot, sca = obj.matrix_basis.decompose()
        if mode == "BASE" and (abs(rot.angle) > 1e-4 or any(abs(s - 1) > 1e-4 for s in sca)):
            notes.append("transformations non appliquées : la 'base' est celle du repère local")
        rapport["objets"].append(
            {"nom": obj.name, "decalage_local": [round(c, 4) for c in point], "position": list(obj.location), "notes": notes}
        )
    return rapport


# --- Géométrie (bmesh) -------------------------------------------------------------------------------------------


def fusionner_sommets(noms, distance=1e-4):
    """Merge by Distance (bmesh.ops.remove_doubles), seuil en studs."""
    rapport = {"objets": []}
    for nom in _liste(noms):
        obj = _objet(nom)
        me = _mesh_modifiable(obj, rapport)
        avant = len(me.vertices)

        def operation(bm):
            bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=distance)

        _avec_bmesh(me, operation)
        rapport["objets"].append({"nom": obj.name, "sommets_avant": avant, "sommets_apres": len(me.vertices)})
    return rapport


def recalculer_normales(noms, interieur=False):
    """Recalculate Normals (bmesh.ops.recalc_face_normals) ; interieur=True les retourne ensuite."""
    rapport = {"objets": []}
    for nom in _liste(noms):
        obj = _objet(nom)
        me = _mesh_modifiable(obj, rapport)

        def operation(bm):
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
            if interieur:
                bmesh.ops.reverse_faces(bm, faces=bm.faces[:])

        _avec_bmesh(me, operation)
        rapport["objets"].append({"nom": obj.name, "faces": len(me.polygons)})
    return rapport


def trianguler(noms, methode_quads="BEAUTY", methode_ngons="BEAUTY"):
    """Triangule (bmesh.ops.triangulate). Quads : BEAUTY, FIXED, ALTERNATE, SHORT_EDGE, LONG_EDGE ;
    n-gons : BEAUTY, EAR_CLIP. Facultatif : l'export FBX du kit triangule déjà (use_triangles)."""
    rapport = {"objets": []}
    for nom in _liste(noms):
        obj = _objet(nom)
        me = _mesh_modifiable(obj, rapport)
        avant = len(me.polygons)

        def operation(bm):
            bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method=methode_quads, ngon_method=methode_ngons)

        _avec_bmesh(me, operation)
        rapport["objets"].append({"nom": obj.name, "faces_avant": avant, "triangles": len(me.polygons)})
    return rapport


def appliquer_modificateurs(noms):
    """Remplace le mesh par sa version évaluée (modificateurs appliqués) puis vide la pile."""
    rapport = {"objets": []}
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for nom in _liste(noms):
        obj = _objet(nom)
        _sortir_mode_edition(obj)
        if not obj.modifiers:
            rapport["objets"].append({"nom": obj.name, "modificateurs": 0})
            continue
        types = [m.type for m in obj.modifiers]
        ancien = obj.data
        nouveau = bpy.data.meshes.new_from_object(
            obj.evaluated_get(depsgraph), preserve_all_data_layers=True, depsgraph=depsgraph
        )
        obj.modifiers.clear()
        obj.data = nouveau
        nom_mesh = ancien.name
        if ancien.users == 0:
            bpy.data.meshes.remove(ancien)
        nouveau.name = nom_mesh
        depsgraph.update()
        rapport["objets"].append({"nom": obj.name, "appliques": types, "faces": len(nouveau.polygons)})
    return rapport


def decimer(noms, ratio=None, triangles_cible=None):
    """Réduit le nombre de triangles (modificateur DECIMATE en Collapse, appliqué aussitôt).
    Donner ratio (0..1) ou triangles_cible ; le compte final est relu après application."""
    if (ratio is None) == (triangles_cible is None):
        raise ValueError("Donner ratio ou triangles_cible (un seul)")
    rapport = {"objets": []}
    for nom in _liste(noms):
        obj = _objet(nom)
        me = _mesh_modifiable(obj, rapport)
        me.calc_loop_triangles()
        avant = len(me.loop_triangles)
        r = ratio if ratio is not None else min(1.0, max(0.0, triangles_cible / max(avant, 1)))
        modif = obj.modifiers.new(name="Kit_Decimer", type="DECIMATE")
        modif.decimate_type = "COLLAPSE"
        modif.ratio = r
        modif.use_collapse_triangulate = True
        # Le modificateur doit être le dernier de la pile : on applique toute la pile.
        appliquer_modificateurs([obj.name])
        obj.data.calc_loop_triangles()
        rapport["objets"].append(
            {"nom": obj.name, "triangles_avant": avant, "ratio": round(r, 4), "triangles_apres": len(obj.data.loop_triangles)}
        )
    return rapport


# --- Noms et matériaux -------------------------------------------------------------------------------------------


def nom_ascii(texte, repli="Objet"):
    """'Tonneau à vin 01' -> 'Tonneau_a_vin_01' : ASCII, lettres/chiffres/_ seulement, sans _ en double."""
    decompose = unicodedata.normalize("NFKD", str(texte))
    ascii_ = decompose.encode("ascii", "ignore").decode("ascii")
    propre = re.sub(r"[^A-Za-z0-9_]+", "_", ascii_).strip("_")
    propre = re.sub(r"_+", "_", propre)
    if not propre:
        propre = repli
    if propre[0].isdigit():
        propre = repli + "_" + propre
    return propre[:60]


def _nom_libre(base, existants):
    if base not in existants:
        return base
    i = 2
    while f"{base}_{i}" in existants:
        i += 1
    return f"{base}_{i}"


def renommer(noms, nouveaux=None, prefixe=None, renommer_mesh=True):
    """Renomme en ASCII sûr. nouveaux : {ancien: nouveau} facultatif ; prefixe : ajouté devant (ex. 'Village_').
    Le mesh prend le nom de l'objet (le Reimport Studio apparie par nom, art/modeling/reimport.md)."""
    rapport = {"renommes": {}}
    for nom in _liste(noms):
        obj = bpy.data.objects.get(nom)
        if obj is None:
            raise ValueError("Objet introuvable : " + str(nom))
        voulu = (nouveaux or {}).get(nom, nom)
        base = nom_ascii((prefixe or "") + voulu)
        existants = {o.name for o in bpy.data.objects if o != obj}
        final = _nom_libre(base, existants)
        obj.name = final
        if renommer_mesh and obj.type == "MESH" and obj.data.users == 1:
            obj.data.name = final
        rapport["renommes"][nom] = obj.name
    return rapport


def retirer_materiaux_inutilises(noms, purger=False):
    """Retire les slots que aucune face n'utilise (indices remappés). purger=True supprime aussi de bpy.data
    les matériaux qui n'ont plus aucun utilisateur (hors fake user)."""
    rapport = {"objets": [], "purges": []}
    for nom in _liste(noms):
        obj = _objet(nom)
        me = _mesh_modifiable(obj, rapport)
        nb_slots = len(me.materials)
        if nb_slots == 0:
            rapport["objets"].append({"nom": obj.name, "retires": []})
            continue
        indices = [0] * len(me.polygons)
        me.polygons.foreach_get("material_index", indices)
        utilises = sorted({i for i in indices if i < nb_slots})
        if len(utilises) == nb_slots:
            rapport["objets"].append({"nom": obj.name, "retires": []})
            continue
        anciens = list(me.materials)
        remap = {ancien: nouveau for nouveau, ancien in enumerate(utilises)}
        retires = [anciens[i].name if anciens[i] else None for i in range(nb_slots) if i not in remap]
        me.materials.clear()
        for i in utilises:
            me.materials.append(anciens[i])
        me.polygons.foreach_set("material_index", [remap.get(i, 0) for i in indices])
        me.update()
        rapport["objets"].append({"nom": obj.name, "retires": retires})
    if purger:
        for mat in list(bpy.data.materials):
            if mat.users == 0 and not mat.use_fake_user:
                rapport["purges"].append(mat.name)
                bpy.data.materials.remove(mat)
    return rapport


# --- Tout-en-un --------------------------------------------------------------------------------------------------


def nettoyer_tout(noms, distance=1e-4, triangles=False, origine="BASE", placer_a_zero=True, prefixe=None):
    """Chaîne standard avant export : modificateurs, rotation+échelle, fusion, normales, (triangulation),
    origine, matériaux inutilisés, noms ASCII. Renvoie le rapport de chaque étape."""
    noms = _liste(noms)
    etapes = {}
    etapes["modificateurs"] = appliquer_modificateurs(noms)
    etapes["transformations"] = appliquer_transformations(noms, position=False, rotation=True, echelle=True)
    etapes["fusion"] = fusionner_sommets(noms, distance=distance)
    etapes["normales"] = recalculer_normales(noms)
    if triangles:
        etapes["triangulation"] = trianguler(noms)
    if origine:
        etapes["origine"] = definir_origine(noms, mode=origine, placer_a_zero=placer_a_zero)
    etapes["materiaux"] = retirer_materiaux_inutilises(noms)
    etapes["noms"] = renommer(noms, prefixe=prefixe)
    return {"noms_finaux": list(etapes["noms"]["renommes"].values()), "etapes": etapes}
