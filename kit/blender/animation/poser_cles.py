# poser_cles.py : DefinitionAnimation du kit Luau <-> action Blender sur une armature R15.
#   poser_definition    : définition (JSON de Sequence.EnTable) → action avec clés de pose (quaternions + position).
#   extraire_definition : action Blender (clés, contraintes, IK compris) → définition JSON pour
#                         Sequence.DepuisTable : retour vers Roblox SANS import FBX ni clic.
#
# Exécution par Claude (MCP Blender, outil execute_blender_code) :
#   import runpy, json
#   m = runpy.run_path(r"<RACINE_PANEL>/kit/blender/animation/poser_cles.py")
#   definition = json.loads(r'''<JSON renvoyé par execute_luau : HttpService:JSONEncode(Sequence.EnTable(def))>''')
#   print(json.dumps(m["poser_definition"]("RigR15", definition), ensure_ascii=False, indent=1))
#   ... retouches dans Blender ...
#   print(json.dumps(m["extraire_definition"]("RigR15")))   # → coller dans Sequence.DepuisTable(JSONDecode(...))
# Repli si runpy est refusé : coller tout ce fichier puis l'appel dans le même code.
#
# Prérequis : Blender 5.2, armature dont les os portent les noms des parties R15 (rig_depuis_studio.py, ou FBX
# Roblox importé ; voir rig_r15_info.py), hiérarchie d'os = hiérarchie R15, mode Objet.
#
# Conversion (repères) :
#   Pose Roblox T (Transform du joint, repère du joint J, axes Roblox X droite / Y haut / Z arrière).
#   Jr = rotation de J par rapport à la racine (propriété d'os « roblox_repere » posée par rig_depuis_studio.py ;
#   absente = identité, exact pour le R15 standard dont les repères de joints sont alignés sur le personnage).
#   S = axes Roblox → espace armature (colonnes droite, haut, arrière ; détectées, défaut perso tourné vers -Y :
#   X_r = -X_b, Y_r = +Z_b, Z_r = +Y_b). e = unités d'armature par stud.
#   Mouvement relatif au parent, autour de la tête d'os p : D = Tr(p) · (S·Jr) T (S·Jr)⁻¹ · Tr(-p) (translation × e).
#   Blender : pose_enfant = pose_parent · rest_parent⁻¹ · rest_enfant · basis  ⇒  basis = rest⁻¹ · D · rest.
#   Inverse (extraction) : D = (P_parent · R_parent⁻¹)⁻¹ · (P_enfant · R_enfant⁻¹) avec P = PoseBone.matrix.
# Dérivation validée sur le papier ; valider sur un nouveau rig par un aller-retour (skill, étape Blender).

import math

import bpy
from mathutils import Matrix, Quaternion, Vector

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
RACINE_R15 = "HumanoidRootPart"
PRIORITES = ("Idle", "Movement", "Action", "Action2", "Action3", "Action4", "Core")
EPS = 1e-4

# Style du kit → (interpolation Blender, easing par direction). Directions au sens TweenService :
# Entree = départ lent = EASE_IN de Blender.
INTERPOLATIONS = {
    "Lineaire": "LINEAR",
    "Constant": "CONSTANT",
    "Cubique": "CUBIC",
    "Rebond": "BOUNCE",
    "Elastique": "ELASTIC",
}
EASINGS = {"Entree": "EASE_IN", "Sortie": "EASE_OUT", "EntreeSortie": "EASE_IN_OUT"}
STYLES_INVERSES = {"LINEAR": "Lineaire", "CONSTANT": "Constant", "CUBIC": "Cubique", "BOUNCE": "Rebond",
                   "ELASTIC": "Elastique", "BEZIER": "Cubique", "SINE": "Cubique", "QUAD": "Cubique"}
EASINGS_INVERSES = {"EASE_IN": "Entree", "EASE_OUT": "Sortie", "EASE_IN_OUT": "EntreeSortie"}


# --- Repères ---------------------------------------------------------------------------------------------------


def _armature(nom):
    obj = bpy.data.objects.get(nom)
    if obj is None:
        raise ValueError("Armature introuvable : " + str(nom))
    if obj.type != "ARMATURE":
        raise ValueError(f"{nom} est de type {obj.type}, ARMATURE attendu")
    return obj


def correspondance_os(obj, correspondance=None):
    """Partie R15 → nom d'os (même règle que rig_r15_info.py)."""
    noms = [b.name for b in obj.data.bones]
    resultat = {}
    for partie in [RACINE_R15] + list(PARENTS_R15):
        if correspondance and partie in correspondance:
            if correspondance[partie] in noms:
                resultat[partie] = correspondance[partie]
            continue
        if partie in noms:
            resultat[partie] = partie
            continue
        bas = partie.lower()
        for nom in noms:
            n = nom.lower()
            if n == bas or n.endswith("|" + bas) or n.endswith(":" + bas) or n.split(".")[0] == bas:
                resultat[partie] = nom
                break
    return resultat


def _aligner(v):
    v = v.normalized()
    i = max(range(3), key=lambda k: abs(v[k]))
    if abs(v[i]) > math.cos(math.radians(10)):
        a = Vector((0.0, 0.0, 0.0))
        a[i] = 1.0 if v[i] > 0 else -1.0
        return a
    return v


def matrice_axes(obj, corr, axes="auto"):
    """S (3x3) : colonnes = X, Y, Z Roblox exprimés dans l'espace de l'armature."""
    if axes == "-Y":
        droite, haut = Vector((-1.0, 0.0, 0.0)), Vector((0.0, 0.0, 1.0))
    elif axes == "+Y":
        droite, haut = Vector((1.0, 0.0, 0.0)), Vector((0.0, 0.0, 1.0))
    elif axes == "auto":
        bones = obj.data.bones

        def tete(partie):
            nom = corr.get(partie)
            return bones[nom].head_local.copy() if nom else None

        droite = haut = None
        for d, g in (("RightUpperArm", "LeftUpperArm"), ("RightUpperLeg", "LeftUpperLeg")):
            td, tg = tete(d), tete(g)
            if td is not None and tg is not None and (td - tg).length > EPS:
                droite = _aligner(td - tg)
                break
        for h, b in (("Head", "LowerTorso"), ("UpperTorso", "LowerTorso")):
            th, tb = tete(h), tete(b)
            if th is not None and tb is not None and (th - tb).length > EPS:
                haut = th - tb
                break
        if droite is None or haut is None:
            return matrice_axes(obj, corr, "-Y")
        haut = haut - droite * haut.dot(droite)
        if haut.length < EPS:
            return matrice_axes(obj, corr, "-Y")
        haut = _aligner(haut)
    else:
        raise ValueError("axes : 'auto', '-Y' ou '+Y'")
    arriere = droite.cross(haut).normalized()
    s = Matrix((droite, haut, arriere)).transposed()  # colonnes
    return s


def _repere_joint(bone):
    """Jr (3x3, axes Roblox) : rotation du repère du joint par rapport à la racine. Identité si absent."""
    valeurs = bone.get("roblox_repere")
    if valeurs is None or len(valeurs) != 9:
        return Matrix.Identity(3)
    v = [float(x) for x in valeurs]
    return Matrix(((v[0], v[1], v[2]), (v[3], v[4], v[5]), (v[6], v[7], v[8])))


def _echelle(obj, echelle):
    """Unités d'armature par stud. Défaut : propriété « roblox_studs_par_unite » du rig, sinon 1 unité monde =
    1 stud (donc 1 / échelle de l'objet)."""
    if echelle:
        return float(echelle)
    studs = obj.data.get("roblox_studs_par_unite")
    if studs:
        return 1.0 / float(studs)
    s = obj.matrix_world.to_scale()
    moyenne = (abs(s.x) + abs(s.y) + abs(s.z)) / 3.0
    return 1.0 / moyenne if moyenne > EPS else 1.0


def _cframe_vers_matrice(c):
    """12 composantes CFrame (x, y, z, R00…R22) → Matrix 4x4 (axes Roblox)."""
    if isinstance(c, dict):
        r = c.get("Rotation", (0, 0, 0))
        p = c.get("Position", (0, 0, 0))
        # CFrame.Angles(rx, ry, rz) = Rx · Ry · Rz
        rot = (Matrix.Rotation(math.radians(r[0]), 3, "X") @ Matrix.Rotation(math.radians(r[1]), 3, "Y")
               @ Matrix.Rotation(math.radians(r[2]), 3, "Z"))
        m = rot.to_4x4()
        m.translation = Vector(p)
        return m
    if len(c) != 12:
        raise ValueError("Pose : 12 nombres attendus (CFrame:GetComponents)")
    m = Matrix(((c[3], c[4], c[5], c[0]), (c[6], c[7], c[8], c[1]), (c[9], c[10], c[11], c[2]), (0, 0, 0, 1)))
    return m


def _matrice_vers_cframe(m):
    r = m.to_3x3().normalized()
    t = m.translation
    return [t.x, t.y, t.z, r[0][0], r[0][1], r[0][2], r[1][0], r[1][1], r[1][2], r[2][0], r[2][1], r[2][2]]


def _changement(m_roblox, sj, e):
    """Transform du joint (axes du joint) → transform en axes d'armature, translation × e."""
    rot = sj @ m_roblox.to_3x3() @ sj.transposed()
    out = rot.to_4x4()
    out.translation = sj @ m_roblox.translation * e
    return out


def _changement_inverse(m_arm, sj, e):
    rot = sj.transposed() @ m_arm.to_3x3().normalized() @ sj
    out = rot.to_4x4()
    out.translation = sj.transposed() @ m_arm.translation / e
    return out


def basis_depuis_pose(bone, transform_roblox, s, e):
    """Matrix 4x4 matrix_basis de l'os pour la pose Roblox donnée (Matrix 4x4)."""
    sj = s @ _repere_joint(bone)
    a = _changement(transform_roblox, sj, e)
    p = bone.head_local
    d = Matrix.Translation(p) @ a @ Matrix.Translation(-p)
    rest = bone.matrix_local
    return rest.inverted() @ d @ rest


# --- Définition → action ---------------------------------------------------------------------------------------


def _images_completes(definition):
    images = sorted(definition.get("Images", []), key=lambda i: float(i["Temps"]))
    if not images:
        raise ValueError("Images vides")
    dernier = float(images[-1]["Temps"])
    duree = float(definition.get("Duree") or dernier)
    if duree < dernier:
        raise ValueError(f"Duree {duree} avant la dernière image {dernier}")
    if duree > dernier:
        finale = {}
        for image in images:
            for partie, valeur in (image.get("Poses") or {}).items():
                if definition.get("Boucle"):
                    finale.setdefault(partie, valeur)
                else:
                    finale[partie] = valeur
        images.append({"Temps": duree, "Poses": finale})
    return images, duree


def _style(image, partie):
    styles = image.get("StylesParties") or {}
    sp = styles.get(partie) or {}
    style = sp.get("Style") or image.get("Style") or "Lineaire"
    direction = sp.get("Direction") or image.get("Direction") or "EntreeSortie"
    if style not in INTERPOLATIONS:
        raise ValueError(f"Style inconnu : {style}")
    if direction not in EASINGS:
        raise ValueError(f"Direction inconnue : {direction}")
    return INTERPOLATIONS[style], EASINGS[direction]


def _channelbag(action, obj):
    """Slot OBJECT dédié + channelbag (API d'actions par couches, Blender ≥ 4.4 : pas d'Action.fcurves)."""
    slot = action.slots.new(id_type="OBJECT", name=obj.name)
    adt = obj.animation_data or obj.animation_data_create()
    adt.action = action
    adt.action_slot = slot
    layer = action.layers[0] if len(action.layers) else action.layers.new("Layer")
    strip = layer.strips[0] if len(layer.strips) else layer.strips.new(type="KEYFRAME")
    return strip.channelbag(slot, ensure=True)


def poser_definition(nom_armature, definition, nom_action=None, fps=30, axes="auto", echelle=None,
                     correspondance=None, remplacer=True):
    """Crée l'action (nom = definition['Nom'] par défaut) et l'assigne à l'armature. Images = Temps × fps, à partir
    de l'image 0. Règle la scène : fps, plage 0..fin. Renvoie un rapport."""
    obj = _armature(nom_armature)
    corr = correspondance_os(obj, correspondance)
    s = matrice_axes(obj, corr, axes)
    e = _echelle(obj, echelle)
    images, duree = _images_completes(definition)
    scene = bpy.context.scene
    avertissements = []
    frames = [round(float(i["Temps"]) * fps) for i in images]
    if len(set(frames)) != len(frames):
        raise ValueError(f"Deux images tombent sur la même image à {fps} images/s : espacer les Temps "
                         f"d'au moins 1/{fps} s")

    nom = nom_action or definition.get("Nom") or "Animation"
    ancienne = bpy.data.actions.get(nom)
    if ancienne is not None:
        if not remplacer:
            raise ValueError(f"Action {nom} existe déjà (remplacer=True pour l'écraser)")
        bpy.data.actions.remove(ancienne)
    action = bpy.data.actions.new(nom)
    action.use_fake_user = True
    cb = _channelbag(action, obj)

    if scene.render.fps != fps or abs(scene.render.fps_base - 1.0) > EPS:
        avertissements.append(f"Scène réglée à {fps} images/s (avant : {scene.render.fps}/{scene.render.fps_base})")
    scene.render.fps = fps
    scene.render.fps_base = 1.0

    parties_animees = []
    for image in images:
        for partie in (image.get("Poses") or {}):
            if partie not in parties_animees:
                parties_animees.append(partie)
    sans_os = [p for p in parties_animees if p not in corr]
    if sans_os:
        avertissements.append("Parties sans os (ignorées) : " + ", ".join(sans_os))

    # Os non animés par la définition : remis au repos (sans clé).
    for partie, nom_os in corr.items():
        if partie not in parties_animees:
            pb = obj.pose.bones[nom_os]
            pb.matrix_basis = Matrix.Identity(4)

    nb_cles = 0
    for partie in parties_animees:
        if partie not in corr:
            continue
        nom_os = corr[partie]
        bone = obj.data.bones[nom_os]
        pb = obj.pose.bones[nom_os]
        pb.rotation_mode = "QUATERNION"
        chemin = 'pose.bones["%s"]' % bpy.utils.escape_identifier(nom_os)
        courbes_rot = [cb.fcurves.ensure(chemin + ".rotation_quaternion", index=i, group_name=nom_os) for i in range(4)]
        courbes_pos = [cb.fcurves.ensure(chemin + ".location", index=i, group_name=nom_os) for i in range(3)]
        precedent = None
        for image in images:
            valeur = (image.get("Poses") or {}).get(partie)
            if valeur is None:
                continue
            basis = basis_depuis_pose(bone, _cframe_vers_matrice(valeur), s, e)
            quat = basis.to_quaternion()
            if precedent is not None and precedent.dot(quat) < 0:
                quat.negate()  # chemin le plus court entre deux clés
            precedent = quat.copy()
            loc = basis.translation
            frame = round(float(image["Temps"]) * fps)
            interpolation, easing = _style(image, partie)
            for courbe, v in zip(courbes_rot + courbes_pos, list(quat) + list(loc)):
                k = courbe.keyframe_points.insert(frame, v, options={"FAST"})
                k.interpolation = interpolation
                k.easing = easing
            nb_cles += 1
        for courbe in courbes_rot + courbes_pos:
            courbe.update()

    # LowerTorso : déplacement horizontal = animation qui n'est plus « sur place » (spec Roblox).
    for image in images:
        valeur = (image.get("Poses") or {}).get("LowerTorso")
        if valeur is not None:
            t = _cframe_vers_matrice(valeur).translation
            if abs(t.x) > 0.05 or abs(t.z) > 0.05:
                avertissements.append(f"LowerTorso déplacé horizontalement à {image['Temps']} s (anim non sur place)")
                break

    for marqueur in definition.get("Marqueurs") or []:
        texte = marqueur["Nom"] + ("=" + marqueur["Valeur"] if marqueur.get("Valeur") else "")
        m = action.pose_markers.new(texte)
        m.frame = round(float(marqueur["Temps"]) * fps)

    fin = round(duree * fps)
    action.use_frame_range = True
    action.frame_range = (0.0, float(fin))
    action.use_cyclic = bool(definition.get("Boucle"))
    scene.frame_start = 0
    scene.frame_end = fin
    scene.frame_set(0)
    obj["roblox_priorite"] = definition.get("Priorite", "Action")
    obj["roblox_boucle"] = bool(definition.get("Boucle"))

    return {
        "action": action.name,
        "images": [round(float(i["Temps"]) * fps) for i in images],
        "fin": fin,
        "fps": fps,
        "parties": [p for p in parties_animees if p in corr],
        "cles": nb_cles,
        "axes_S_colonnes": [[round(s[r][c], 3) for r in range(3)] for c in range(3)],
        "unites_par_stud": round(e, 4),
        "avertissements": avertissements,
    }


# --- Action → définition ---------------------------------------------------------------------------------------


def _images_cles(obj, corr):
    """Images portant au moins une clé sur un os R15 de l'action assignée."""
    adt = obj.animation_data
    if adt is None or adt.action is None or adt.action_slot is None:
        raise ValueError("Aucune action assignée à l'armature")
    action = adt.action
    images = set()
    noms = set(corr.values())
    for layer in action.layers:
        for strip in layer.strips:
            cb = strip.channelbag(adt.action_slot)
            if cb is None:
                continue
            for fc in cb.fcurves:
                if not fc.data_path.startswith("pose.bones["):
                    continue
                nom = fc.data_path.split('"')[1] if '"' in fc.data_path else ""
                if nom in noms:
                    for k in fc.keyframe_points:
                        images.add(int(round(k.co[0])))
    return sorted(images), action


def _style_a_image(action, slot, nom_os, frame):
    for layer in action.layers:
        for strip in layer.strips:
            cb = strip.channelbag(slot)
            if cb is None:
                continue
            chemin = 'pose.bones["%s"]' % bpy.utils.escape_identifier(nom_os)
            for fc in cb.fcurves:
                if fc.data_path.startswith(chemin):
                    for k in fc.keyframe_points:
                        if abs(k.co[0] - frame) < 0.5:
                            style = STYLES_INVERSES.get(k.interpolation, "Lineaire")
                            direction = EASINGS_INVERSES.get(k.easing, "EntreeSortie")
                            if k.interpolation == "BEZIER":
                                direction = "EntreeSortie"
                            return style, direction
    return None, None


def extraire_definition(nom_armature, nom=None, images=None, pas=None, priorite=None, boucle=None, axes="auto",
                        echelle=None, correspondance=None, chiffres=5):
    """Échantillonne la pose évaluée (contraintes et IK inclus) et renvoie un dict au format Sequence.EnTable.
    images : liste d'images à lire ; pas : une image sur `pas` sur toute la plage ; défaut : images portant des clés.
    Avec contraintes/IK, préférer pas=1 (Style Lineaire, échantillonnage dense)."""
    obj = _armature(nom_armature)
    corr = correspondance_os(obj, correspondance)
    s = matrice_axes(obj, corr, axes)
    e = _echelle(obj, echelle)
    scene = bpy.context.scene
    fps = scene.render.fps / scene.render.fps_base
    adt = obj.animation_data
    action = adt.action if adt else None

    if images is None:
        if pas:
            debut, fin = (int(action.frame_range[0]), int(action.frame_range[1])) if action else (scene.frame_start, scene.frame_end)
            images = list(range(debut, fin + 1, int(pas)))
            if images[-1] != fin:
                images.append(fin)
        else:
            images, action = _images_cles(obj, corr)
    if not images:
        raise ValueError("Aucune image à extraire")
    origine = images[0]
    courante = scene.frame_current
    parties = [p for p in PARENTS_R15 if p in corr]
    sortie = []
    avertissements = []
    try:
        for frame in images:
            scene.frame_set(int(frame))
            deltas = {}
            for partie in [RACINE_R15] + parties:
                if partie in corr:
                    nom_os = corr[partie]
                    deltas[partie] = obj.pose.bones[nom_os].matrix @ obj.data.bones[nom_os].matrix_local.inverted()
            poses = {}
            for partie in parties:
                bone = obj.data.bones[corr[partie]]
                parent = PARENTS_R15[partie]
                d_parent = deltas.get(parent, Matrix.Identity(4))
                d_rel = d_parent.inverted() @ deltas[partie]
                p = bone.head_local
                a = Matrix.Translation(-p) @ d_rel @ Matrix.Translation(p)
                sj = s @ _repere_joint(bone)
                t = _changement_inverse(a, sj, e)
                poses[partie] = [round(x, chiffres) for x in _matrice_vers_cframe(t)]
            image = {"Temps": round((frame - origine) / fps, 4), "Poses": poses}
            if action is not None and pas is None:
                style, direction = _style_a_image(action, adt.action_slot, corr.get("LowerTorso", ""), frame)
                for partie in parties:
                    if style:
                        break
                    style, direction = _style_a_image(action, adt.action_slot, corr[partie], frame)
                image["Style"] = style or "Lineaire"
                image["Direction"] = direction or "EntreeSortie"
            else:
                image["Style"] = "Lineaire"
            sortie.append(image)
            lt = poses.get("LowerTorso")
            if lt and (abs(lt[0]) > 0.05 or abs(lt[2]) > 0.05) and not avertissements:
                avertissements.append(f"LowerTorso déplacé horizontalement à l'image {frame} (anim non sur place)")
    finally:
        scene.frame_set(courante)

    marqueurs = []
    if action is not None:
        for m in action.pose_markers:
            nom_m, _, valeur = m.name.partition("=")
            entree = {"Temps": round((m.frame - origine) / fps, 4), "Nom": nom_m}
            if valeur:
                entree["Valeur"] = valeur
            marqueurs.append(entree)

    prio = priorite or obj.get("roblox_priorite") or "Action"
    if prio not in PRIORITES:
        raise ValueError(f"Priorité inconnue : {prio}")
    return {
        "Nom": nom or (action.name if action else "Animation"),
        "Boucle": bool(boucle if boucle is not None else obj.get("roblox_boucle", False)),
        "Priorite": prio,
        "Images": sortie,
        "Marqueurs": marqueurs,
        "Avertissements": avertissements,
    }
