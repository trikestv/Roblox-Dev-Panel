# inspecter.py : rapport JSON de la scène ou d'objets précis, avant export vers Roblox.
#
# Exécution par Claude (MCP Blender, outil execute_blender_code) :
#   import runpy, json
#   m = runpy.run_path(r"<RACINE_PANEL>/kit/blender/modele/inspecter.py")
#   print(json.dumps(m["inspecter"](["Caisse"]), ensure_ascii=False, indent=1))
# runpy.run_path exécute le fichier (définitions seulement, aucun effet de bord) et renvoie ses fonctions.
# Repli si runpy est refusé : coller tout ce fichier puis l'appel dans le même code.
# inspecter(None) = objets sélectionnés, ou tous les objets de la scène si rien n'est sélectionné.
#
# Prérequis : Blender 5.2, mode Objet conseillé (en mode Édition, les données sont relues via update_from_editmode).
# Ne modifie rien. Convention du kit : 1 unité Blender = 1 stud (Unit System = None), 1 stud = 0,28 m
# [physics/units.md]. Axes Roblox : X = X Blender, Y (haut) = Z Blender, Z = Y Blender (au signe près).

import math

import bmesh
import bpy
from mathutils import Vector

STUD_EN_METRES = 0.28  # [physics/units.md] 1 stud = 28 cm
TRIANGLES_MAX = 20000  # [art/modeling/specifications.md] par mesh importé
TRIANGLES_CONSEILLES_PROP = 5000  # choix du kit : prop courant 500 à 5 000
TAILLE_PART_MAX = 2048  # [BasePart.yaml Size] studs par axe
TAILLE_PHYSIQUE_MIN = 0.05  # [BasePart.yaml Size] taille physique minimale
SUFFIXES_SPECIAUX = ("_Att", "_OuterCage", "_InnerCage")  # [parts/meshes.md] conversions à l'import
EPS = 1e-4


def _arrondi(valeur, chiffres=3):
    return round(float(valeur), chiffres)


def _vec(v, chiffres=3):
    return [_arrondi(c, chiffres) for c in v]


def _objets_cibles(noms):
    if noms:
        objets = []
        for nom in noms:
            obj = bpy.data.objects.get(nom)
            if obj is None:
                raise ValueError("Objet introuvable : " + str(nom))
            objets.append(obj)
        return objets
    couche = bpy.context.view_layer
    selection = [o for o in couche.objects if o.select_get()]
    return selection if selection else list(bpy.context.scene.objects)


def _rapport_scene():
    scene = bpy.context.scene
    unites = scene.unit_settings
    avert = []
    if unites.system != "NONE":
        avert.append("Unit System = " + unites.system + " : la doc Roblox demande None (art/blender.md).")
    if abs(unites.scale_length - 1.0) > 1e-6:
        avert.append("Unit Scale = " + str(unites.scale_length) + " : garder 1.0 pour 1 unité = 1 stud.")
    if unites.system_rotation != "DEGREES":
        avert.append("Rotation en radians : la doc Roblox demande Degrees.")
    return {
        "blender": bpy.app.version_string,
        "fichier": bpy.data.filepath or "(non enregistré)",
        "scene": scene.name,
        "unites": {
            "systeme": unites.system,
            "echelle": _arrondi(unites.scale_length, 6),
            "rotation": unites.system_rotation,
        },
        "avertissements": avert,
    }


def _transformations(obj):
    loc, rot, echelle = obj.matrix_basis.decompose()
    rotation_ok = abs(rot.angle) < EPS or abs(rot.angle - 2 * math.pi) < EPS
    echelle_ok = all(abs(s - 1.0) < EPS for s in echelle)
    return {
        "position": _vec(loc),
        "rotation_degres": _vec([math.degrees(a) for a in rot.to_euler()], 2),
        "echelle": _vec(echelle, 4),
        "rotation_appliquee": rotation_ok,
        "echelle_appliquee": echelle_ok,
        "echelle_negative": any(s < 0 for s in echelle),
        "a_l_origine": loc.length < EPS,
    }


def _boite_monde(obj):
    coins = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    mini = [min(c[i] for c in coins) for i in range(3)]
    maxi = [max(c[i] for c in coins) for i in range(3)]
    return mini, maxi


def _topologie(me):
    bm = bmesh.new()
    try:
        bm.from_mesh(me)
        bords = fils = multi = incoherentes = 0
        for e in bm.edges:
            nb_faces = len(e.link_faces)
            if e.is_wire:
                fils += 1
            elif e.is_boundary:
                bords += 1
            elif nb_faces > 2:
                multi += 1
            elif e.is_manifold and not e.is_contiguous:
                incoherentes += 1
        isoles = sum(1 for v in bm.verts if not v.link_edges)
        degenerees = sum(1 for f in bm.faces if f.calc_area() < 1e-8)
        ferme = bords == 0 and fils == 0 and multi == 0 and len(bm.faces) > 0
        volume = bm.calc_volume(signed=True) if ferme else None
        return {
            "aretes_bord": bords,  # trous : le mesh n'est pas étanche
            "aretes_fil": fils,  # arêtes sans face
            "aretes_plus_de_2_faces": multi,
            "normales_incoherentes": incoherentes,  # arêtes entre faces d'orientation opposée
            "sommets_isoles": isoles,
            "faces_degenerees": degenerees,
            "etanche": ferme,
            "volume_signe": _arrondi(volume, 4) if volume is not None else None,
        }
    finally:
        bm.free()


def _uv(me):
    couches = [c.name for c in me.uv_layers]
    active = me.uv_layers.active
    plage = None
    if active is not None and len(active.data) > 0:
        us = [d.uv[0] for d in active.data]
        vs = [d.uv[1] for d in active.data]
        plage = {"u": [_arrondi(min(us)), _arrondi(max(us))], "v": [_arrondi(min(vs)), _arrondi(max(vs))]}
    return couches, (active.name if active else None), plage


def _materiaux(obj, me):
    slots = [s.material.name if s.material else None for s in obj.material_slots]
    utilises = sorted({p.material_index for p in me.polygons})
    inutilises = [i for i in range(len(slots)) if i not in utilises]
    return slots, utilises, inutilises


def _rapport_mesh(obj, depsgraph):
    avert = []
    if obj.mode == "EDIT":
        obj.update_from_editmode()
    evalue = obj.evaluated_get(depsgraph)
    me = evalue.to_mesh(preserve_all_data_layers=True, depsgraph=depsgraph)
    try:
        me.calc_loop_triangles()
        triangles = len(me.loop_triangles)
        ngons = sum(1 for p in me.polygons if p.loop_total > 4)
        quads = sum(1 for p in me.polygons if p.loop_total == 4)
        lisses = sum(1 for p in me.polygons if p.use_smooth)
        topo = _topologie(me)
        couches_uv, uv_active, plage_uv = _uv(me)
        slots, utilises, inutilises = _materiaux(obj, me)
        couleurs = [
            {"nom": a.name, "type": a.data_type, "domaine": a.domain} for a in me.color_attributes
        ]
        couleur_active = me.color_attributes.active_color_name if len(me.color_attributes) else None
        nb_sommets = len(me.vertices)
        nb_faces = len(me.polygons)
    finally:
        evalue.to_mesh_clear()

    if triangles > TRIANGLES_MAX:
        avert.append(f"{triangles} triangles > {TRIANGLES_MAX} : refusé à l'import, décimer ou découper.")
    elif triangles > TRIANGLES_CONSEILLES_PROP:
        avert.append(f"{triangles} triangles : lourd pour un prop (viser 500 à 5 000).")
    if ngons:
        avert.append(f"{ngons} n-gons : trianguler ou passer en quads (art/modeling/specifications.md).")
    if not topo["etanche"]:
        avert.append("Mesh non étanche (trous, arêtes fil ou > 2 faces) : la spec Roblox demande un mesh watertight.")
    if topo["normales_incoherentes"]:
        avert.append("Normales incohérentes : lancer nettoyer.recalculer_normales.")
    if topo["volume_signe"] is not None and topo["volume_signe"] < 0:
        avert.append("Volume négatif : normales tournées vers l'intérieur, recalculer.")
    if topo["faces_degenerees"]:
        avert.append(f"{topo['faces_degenerees']} faces d'aire nulle : fusionner les sommets proches.")
    if len(couches_uv) > 1:
        avert.append("Plusieurs couches UV : Roblox n'en lit qu'une (texture-specifications.md).")
    if plage_uv and (plage_uv["u"][0] < -EPS or plage_uv["u"][1] > 1 + EPS or plage_uv["v"][0] < -EPS or plage_uv["v"][1] > 1 + EPS):
        avert.append("UV hors de 0..1 : à corriger si le mesh est texturé.")
    if len(utilises) > 1:
        avert.append(f"{len(utilises)} matériaux utilisés : un seul par MeshPart côté Roblox, séparer l'objet.")
    if inutilises:
        avert.append("Slots de matériaux inutilisés : nettoyer.retirer_materiaux_inutilises.")
    if len(couleurs) > 1:
        avert.append("Plusieurs attributs couleur : garder un seul (l'export peut prendre le premier).")
    if obj.data.shape_keys:
        avert.append("Shape keys présentes : non gérées pour un prop statique.")
    if obj.modifiers:
        avert.append("Modificateurs non appliqués : comptés ici sur le mesh évalué ; l'export FBX les applique.")
    return {
        "triangles": triangles,
        "sommets": nb_sommets,
        "faces": nb_faces,
        "quads": quads,
        "ngons": ngons,
        "faces_lisses": lisses,
        "topologie": topo,
        "uv": {"couches": couches_uv, "active": uv_active, "plage": plage_uv},
        "materiaux": {"slots": slots, "indices_utilises": utilises, "slots_inutilises": inutilises},
        "couleurs": {"attributs": couleurs, "active": couleur_active},
        "modificateurs": [{"nom": m.name, "type": m.type} for m in obj.modifiers],
    }, avert


def _rapport_objet(obj, depsgraph, noms_vus):
    avert = []
    rapport = {"nom": obj.name, "type": obj.type, "parent": obj.parent.name if obj.parent else None}
    if not obj.name.isascii() or " " in obj.name:
        avert.append("Nom non ASCII ou avec espaces : nettoyer.renommer (le Reimport apparie par nom).")
    if obj.name in noms_vus:
        avert.append("Nom en double.")
    noms_vus.add(obj.name)
    if obj.name.endswith(SUFFIXES_SPECIAUX):
        avert.append("Suffixe spécial : deviendra Attachment ou cage à l'import (parts/meshes.md).")

    rapport["transformations"] = _transformations(obj)
    t = rapport["transformations"]
    if obj.type == "MESH":
        if not t["rotation_appliquee"] or not t["echelle_appliquee"]:
            avert.append("Rotation/échelle non appliquées : nettoyer.appliquer_transformations.")
        if t["echelle_negative"]:
            avert.append("Échelle négative : normales inversées après application, vérifier.")

    dims = obj.dimensions
    studs = {"x": _arrondi(dims[0]), "y_hauteur": _arrondi(dims[2]), "z": _arrondi(dims[1])}
    rapport["dimensions_studs_roblox"] = studs
    rapport["dimensions_metres_reels"] = {k: _arrondi(v * STUD_EN_METRES) for k, v in studs.items()}
    rapport["hauteur_en_personnages"] = _arrondi(dims[2] / 5.0, 2)  # avatar classique ≈ 5 studs

    mini, maxi = _boite_monde(obj)
    origine = obj.matrix_world.translation
    base = [(mini[0] + maxi[0]) / 2, (mini[1] + maxi[1]) / 2, mini[2]]
    rapport["boite_monde"] = {"min": _vec(mini), "max": _vec(maxi)}
    rapport["origine_en_bas_au_centre"] = all(abs(origine[i] - base[i]) < 1e-3 for i in range(3))

    if obj.type == "MESH":
        details, avert_mesh = _rapport_mesh(obj, depsgraph)
        rapport.update(details)
        avert.extend(avert_mesh)
        for i, v in enumerate(dims):
            if v > TAILLE_PART_MAX:
                avert.append(f"Dimension {_arrondi(v)} > {TAILLE_PART_MAX} studs (limite BasePart.Size).")
            elif 0 < v < TAILLE_PHYSIQUE_MIN:
                avert.append(f"Dimension {_arrondi(v)} < {TAILLE_PHYSIQUE_MIN} stud (sous la taille physique minimale).")
        if not rapport["origine_en_bas_au_centre"]:
            avert.append("Origine pas en bas au centre : nettoyer.definir_origine(mode='BASE') (pivot Roblox).")
    rapport["avertissements"] = avert
    return rapport


def inspecter(noms=None):
    """Rapport (dict sérialisable en JSON) de la scène et des objets. noms : liste de noms ou None."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    objets = _objets_cibles(noms)
    noms_vus = set()
    rapports = [_rapport_objet(o, depsgraph, noms_vus) for o in objets]
    meshes = [r for r in rapports if r["type"] == "MESH"]
    return {
        "scene": _rapport_scene(),
        "total": {
            "objets": len(rapports),
            "meshes": len(meshes),
            "triangles": sum(r.get("triangles", 0) for r in meshes),
            "avec_avertissements": sum(1 for r in rapports if r["avertissements"]),
        },
        "objets": rapports,
    }


def resume(noms=None):
    """Version courte : une ligne par objet (nom, triangles, dimensions studs, nb d'avertissements)."""
    complet = inspecter(noms)
    lignes = []
    for r in complet["objets"]:
        d = r["dimensions_studs_roblox"]
        lignes.append(
            f"{r['nom']} [{r['type']}] tris={r.get('triangles', '-')} "
            f"taille={d['x']}x{d['y_hauteur']}x{d['z']} studs avert={len(r['avertissements'])}"
        )
    lignes.extend("SCENE : " + a for a in complet["scene"]["avertissements"])
    return "\n".join(lignes)
