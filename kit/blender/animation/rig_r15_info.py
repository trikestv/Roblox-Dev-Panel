# rig_r15_info.py : rapport JSON d'une armature R15 dans Blender (FBX Roblox importé, ou rig construit par
# rig_depuis_studio.py) : os, pose de repos, correspondance avec les 15 parties R15, orientation du personnage,
# échelle, actions, et écarts aux exigences Roblox. Ne modifie rien.
#
# Exécution par Claude (MCP Blender, outil execute_blender_code) :
#   import runpy, json
#   m = runpy.run_path(r"<RACINE_PANEL>/kit/blender/animation/rig_r15_info.py")
#   print(json.dumps(m["inspecter_rig"]("RigR15"), ensure_ascii=False, indent=1))
# inspecter_rig(None) : objet actif s'il est une armature, sinon la seule armature de la scène.
# Repli si runpy est refusé : coller tout ce fichier puis l'appel dans le même code.
#
# Prérequis : Blender 5.2 ; une armature dans la scène. Import d'un FBX Roblox (si besoin) :
#   bpy.ops.import_scene.fbx(filepath=r"C:\...\rig.fbx")   (menu « FBX (.fbx) (Legacy) », sans dialogue par script)
# Convention du kit : 1 unité Blender = 1 stud (Unit System None), personnage tourné vers -Y, haut = +Z.

import math

import bpy
from mathutils import Vector

RACINE_R15 = "HumanoidRootPart"
PARENTS_R15 = {
    "LowerTorso": "HumanoidRootPart",
    "UpperTorso": "LowerTorso",
    "Head": "UpperTorso",
    "LeftUpperArm": "UpperTorso",
    "LeftLowerArm": "LeftUpperArm",
    "LeftHand": "LeftLowerArm",
    "RightUpperArm": "UpperTorso",
    "RightLowerArm": "RightUpperArm",
    "RightHand": "RightLowerArm",
    "LeftUpperLeg": "LowerTorso",
    "LeftLowerLeg": "LeftUpperLeg",
    "LeftFoot": "LeftLowerLeg",
    "RightUpperLeg": "LowerTorso",
    "RightLowerLeg": "RightUpperLeg",
    "RightFoot": "RightLowerLeg",
}
OS_RACINES_ROBLOX = ("Root", "HumanoidRootNode", "HumanoidRootPart")  # [avatar/character-bodies/specifications.md]
EPS = 1e-4


def _arrondi(v, chiffres=4):
    return round(float(v), chiffres)


def _vec(v, chiffres=4):
    return [_arrondi(c, chiffres) for c in v]


def _armature(nom):
    if nom:
        obj = bpy.data.objects.get(nom)
        if obj is None:
            raise ValueError("Objet introuvable : " + str(nom))
        if obj.type != "ARMATURE":
            raise ValueError(f"{nom} est de type {obj.type}, ARMATURE attendu")
        return obj
    actif = bpy.context.view_layer.objects.active
    if actif is not None and actif.type == "ARMATURE":
        return actif
    armatures = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    if len(armatures) == 1:
        return armatures[0]
    raise ValueError("Préciser l'armature : " + ", ".join(o.name for o in armatures) if armatures else "Aucune armature")


def correspondance_os(obj, parties=None, correspondance=None):
    """Partie R15 → nom d'os. Ordre : correspondance fournie, nom exact, insensible à la casse, suffixe
    (« Armature|LowerTorso », « mixamo:LowerTorso »), nom suivi d'un suffixe Blender (« LowerTorso.001 »)."""
    parties = list(parties or [RACINE_R15] + list(PARENTS_R15))
    noms = [b.name for b in obj.data.bones]
    resultat = {}
    for partie in parties:
        if correspondance and partie in correspondance:
            if correspondance[partie] in noms:
                resultat[partie] = correspondance[partie]
            continue
        if partie in noms:
            resultat[partie] = partie
            continue
        bas = partie.lower()
        trouve = None
        for nom in noms:
            n = nom.lower()
            if n == bas or n.endswith("|" + bas) or n.endswith(":" + bas) or n.split(".")[0] == bas:
                trouve = nom
                break
        if trouve:
            resultat[partie] = trouve
    return resultat


def _aligner(v):
    """Aligne sur l'axe principal le plus proche si l'écart est < 10°, sinon renvoie v normalisé."""
    v = v.normalized()
    i = max(range(3), key=lambda k: abs(v[k]))
    if abs(v[i]) > math.cos(math.radians(10)):
        a = Vector((0.0, 0.0, 0.0))
        a[i] = 1.0 if v[i] > 0 else -1.0
        return a
    return v


def axes_personnage(obj, corr):
    """Axes Roblox du personnage dans l'espace de l'armature : (droite, haut, arriere) = images de X, Y, Z Roblox.
    Déduits des têtes d'os (bras ou jambes gauche/droite, bassin → tête). Repli : personnage tourné vers -Y."""
    bones = obj.data.bones

    def tete(partie):
        nom = corr.get(partie)
        return bones[nom].head_local.copy() if nom else None

    droite = None
    for d, g in (("RightUpperArm", "LeftUpperArm"), ("RightUpperLeg", "LeftUpperLeg")):
        td, tg = tete(d), tete(g)
        if td is not None and tg is not None and (td - tg).length > EPS:
            droite = td - tg
            break
    haut = None
    for h, b in (("Head", "LowerTorso"), ("UpperTorso", "LowerTorso"), ("Head", "UpperTorso")):
        th, tb = tete(h), tete(b)
        if th is not None and tb is not None and (th - tb).length > EPS:
            haut = th - tb
            break
    if droite is None or haut is None:
        return Vector((-1.0, 0.0, 0.0)), Vector((0.0, 0.0, 1.0)), Vector((0.0, 1.0, 0.0)), False
    droite = _aligner(droite)
    haut = haut - droite * haut.dot(droite)
    if haut.length < EPS:
        return Vector((-1.0, 0.0, 0.0)), Vector((0.0, 0.0, 1.0)), Vector((0.0, 1.0, 0.0)), False
    haut = _aligner(haut)
    arriere = droite.cross(haut).normalized()
    return droite, haut, arriere, True


def _nom_axe(v):
    noms = ("X", "Y", "Z")
    i = max(range(3), key=lambda k: abs(v[k]))
    if abs(abs(v[i]) - 1.0) > 1e-3:
        return "oblique"
    return ("+" if v[i] > 0 else "-") + noms[i]


def _actions(obj):
    adt = obj.animation_data
    resultat = []
    for action in bpy.data.actions:
        cles = 0
        for layer in action.layers:
            for strip in layer.strips:
                for cb in getattr(strip, "channelbags", []):
                    for fc in cb.fcurves:
                        cles += len(fc.keyframe_points)
        resultat.append({
            "nom": action.name,
            "slots": [s.identifier for s in action.slots],
            "plage": _vec(action.frame_range, 2),
            "cles": cles,
            "marqueurs": [{"nom": m.name, "image": m.frame} for m in action.pose_markers],
            "assignee": bool(adt and adt.action == action),
        })
    return resultat


def inspecter_rig(nom=None, correspondance=None):
    obj = _armature(nom)
    scene = bpy.context.scene
    bones = obj.data.bones
    corr = correspondance_os(obj, correspondance=correspondance)
    avertissements = []

    os_liste = []
    for b in bones:
        os_liste.append({
            "nom": b.name,
            "parent": b.parent.name if b.parent else None,
            "tete": _vec(b.head_local),
            "queue": _vec(b.tail_local),
            "longueur": _arrondi(b.length),
            "deformant": b.use_deform,
            "connecte": b.use_connect,
            "repere_roblox": bool(b.get("roblox_repere") is not None),
        })

    manquantes = [p for p in [RACINE_R15] + list(PARENTS_R15) if p not in corr]
    parents_incoherents = []
    for partie, parent in PARENTS_R15.items():
        if partie in corr and parent in corr:
            os_parent = bones[corr[partie]].parent
            if os_parent is None or os_parent.name != corr[parent]:
                parents_incoherents.append({
                    "partie": partie,
                    "parent_attendu": corr[parent],
                    "parent_reel": os_parent.name if os_parent else None,
                })
    utilises = set(corr.values())
    hors_r15 = [b.name for b in bones if b.name not in utilises]

    droite, haut, arriere, detecte = axes_personnage(obj, corr)
    face = _nom_axe(-arriere)
    if not detecte:
        avertissements.append("Orientation non détectée (os gauche/droite ou tête manquants) : -Y supposé")
    elif face != "-Y":
        avertissements.append(f"Personnage tourné vers {face} (convention du kit : -Y). poser_cles gère toute "
                              "orientation ; pour l'export FBX, -Y donne un fichier tourné vers +Z (spec Roblox)")

    if manquantes and manquantes != [RACINE_R15]:
        avertissements.append("Parties R15 sans os : " + ", ".join(manquantes))
    if parents_incoherents:
        avertissements.append("Hiérarchie d'os différente de R15 : poser_cles calcule par parent R15, "
                              "le résultat sera faux pour ces os")
    feuilles = [b.name for b in bones if b.name.lower().endswith("_end")]
    if feuilles:
        avertissements.append("Os de feuille FBX (_end) présents : exporter avec add_leaf_bones=False")
    rot = obj.rotation_euler if obj.rotation_mode not in ("QUATERNION", "AXIS_ANGLE") else obj.matrix_basis.to_euler()
    if any(abs(a) > EPS for a in rot) or any(abs(s - 1.0) > EPS for s in obj.scale):
        avertissements.append("Rotation/échelle de l'objet armature non appliquées (Roblox : rotation 0, échelle 1)")
    if scene.unit_settings.system != "NONE":
        avertissements.append(f"Unit System = {scene.unit_settings.system} (kit : NONE, 1 unité = 1 stud)")

    echelle_monde = obj.matrix_world.to_scale()
    hauteur = None
    if "Head" in corr and "LeftFoot" in corr:
        hauteur = _arrondi(bones[corr["Head"]].tail_local.dot(haut) - bones[corr["LeftFoot"]].head_local.dot(haut), 3)

    return {
        "blender": bpy.app.version_string,
        "armature": obj.name,
        "objet": {
            "position": _vec(obj.location),
            "rotation_deg": _vec([math.degrees(a) for a in rot], 2),
            "echelle": _vec(obj.scale),
            "echelle_monde": _vec(echelle_monde),
        },
        "unites": {
            "systeme": scene.unit_settings.system,
            "scale_length": _arrondi(scene.unit_settings.scale_length),
            "studs_par_unite": obj.data.get("roblox_studs_par_unite"),
        },
        "scene": {
            "fps": scene.render.fps,
            "fps_base": _arrondi(scene.render.fps_base),
            "image_debut": scene.frame_start,
            "image_fin": scene.frame_end,
        },
        "os": os_liste,
        "r15": {
            "correspondance": corr,
            "manquantes": manquantes,
            "parents_incoherents": parents_incoherents,
            "os_hors_r15": hors_r15,
        },
        "orientation": {
            "droite": _vec(droite, 3),
            "haut": _vec(haut, 3),
            "arriere": _vec(arriere, 3),
            "face": face,
            "detectee": detecte,
        },
        "hauteur_pied_tete": hauteur,
        "actions": _actions(obj),
        "avertissements": avertissements,
    }
