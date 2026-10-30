# rig_depuis_studio.py : construit dans Blender une armature R15 identique au rig de Studio (positions des joints,
# hiérarchie, repères), avec des blocs témoins de la taille des parts, à partir du JSON de R15.Decrire.
# Aucun export FBX ni clic : Claude lit le rig dans Studio (execute_luau) et le recrée ici.
#
# Exécution par Claude :
#   1. MCP Studio, execute_luau (datamodel_type "Edit") :
#        local HttpService = game:GetService("HttpService")
#        local Animation = require(<clone du Kit>.Animation)
#        return HttpService:JSONEncode(Animation.R15.Decrire(workspace.RigApercu))   -- rig au repos
#   2. MCP Blender, execute_blender_code :
#        import runpy, json
#        m = runpy.run_path(r"<RACINE_PANEL>/kit/blender/animation/rig_depuis_studio.py")
#        print(json.dumps(m["construire_rig"](json.loads(r'''<JSON>'''), "RigR15"), ensure_ascii=False, indent=1))
# Repli si runpy est refusé : coller tout ce fichier puis l'appel dans le même code.
#
# Prérequis : Blender 5.2, mode Objet. Règle la scène : Unit System None (1 unité = 1 stud), 30 images/s.
# Convention : personnage tourné vers -Y, haut +Z ; Roblox (x, y, z) → Blender (-x, z, y) (rotation propre).
# Chaque os porte le nom de la part enfant du joint (= nom de la Pose Roblox) et la propriété « roblox_repere »
# (rotation du repère du joint relative à la racine, axes Roblox, 9 nombres) lue par poser_cles.py.

import bpy
from mathutils import Matrix, Vector

S_ROBLOX_VERS_BLENDER = Matrix(((-1.0, 0.0, 0.0), (0.0, 0.0, 1.0), (0.0, 1.0, 0.0)))
LONGUEUR_MIN = 0.05
FACES_CUBE = ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3))


def _cframe(c):
    """12 composantes CFrame → (rotation 3x3, position Vector), axes Roblox."""
    if len(c) != 12:
        raise ValueError("CFrame : 12 nombres attendus")
    rot = Matrix(((c[3], c[4], c[5]), (c[6], c[7], c[8]), (c[9], c[10], c[11])))
    return rot, Vector((c[0], c[1], c[2]))


def _vers_blender(v):
    return S_ROBLOX_VERS_BLENDER @ Vector(v)


def _ordre(description):
    """Enfants de joints dans l'ordre parent avant enfant, depuis la racine."""
    racine = description["Racine"]
    joints = description["Joints"]
    ordre, vus, a_traiter = [], {racine}, [racine]
    while a_traiter:
        parent = a_traiter.pop(0)
        for enfant in sorted(n for n, j in joints.items() if j["Parent"] == parent):
            if enfant in vus:
                raise ValueError("Boucle d'articulations autour de " + enfant)
            vus.add(enfant)
            ordre.append(enfant)
            a_traiter.append(enfant)
    orphelins = sorted(set(joints) - vus)
    if orphelins:
        raise ValueError("Joints non reliés à la racine : " + ", ".join(orphelins))
    return ordre


def _supprimer(nom):
    obj = bpy.data.objects.get(nom)
    if obj is None:
        return
    for enfant in list(obj.children):
        donnees = enfant.data
        bpy.data.objects.remove(enfant, do_unlink=True)
        if donnees is not None and donnees.users == 0 and isinstance(donnees, bpy.types.Mesh):
            bpy.data.meshes.remove(donnees)
    donnees = obj.data
    bpy.data.objects.remove(obj, do_unlink=True)
    if donnees is not None and donnees.users == 0 and isinstance(donnees, bpy.types.Armature):
        bpy.data.armatures.remove(donnees)


def _mode(obj, mode):
    bpy.context.view_layer.objects.active = obj
    with bpy.context.temp_override(active_object=obj, object=obj, selected_objects=[obj],
                                   selected_editable_objects=[obj]):
        bpy.ops.object.mode_set(mode=mode)


def construire_rig(description, nom="RigR15", temoins=True, remplacer=False):
    """Crée l'armature `nom` (+ blocs « Temoin_<Part> » attachés aux os). Renvoie un rapport."""
    for cle in ("Racine", "Parties", "Joints"):
        if cle not in description:
            raise ValueError("Description incomplète (attendu : R15.Decrire) : " + cle + " manquant")
    if bpy.data.objects.get(nom) is not None:
        if not remplacer:
            raise ValueError(f"{nom} existe déjà (remplacer=True pour le reconstruire)")
        _supprimer(nom)
    if bpy.context.object is not None and bpy.context.object.mode != "OBJECT":
        _mode(bpy.context.object, "OBJECT")

    racine = description["Racine"]
    parties = description["Parties"]
    joints = description["Joints"]
    ordre = _ordre(description)
    scene = bpy.context.scene
    collection = bpy.context.collection or scene.collection

    donnees = bpy.data.armatures.new(nom)
    obj = bpy.data.objects.new(nom, donnees)
    collection.objects.link(obj)
    obj.show_in_front = True
    donnees["roblox_studs_par_unite"] = 1.0

    taille_racine = parties.get(racine, {}).get("Taille", [2, 2, 1])
    _mode(obj, "EDIT")
    try:
        os_edit = donnees.edit_bones
        eb = os_edit.new(racine)
        eb.head = Vector((0.0, 0.0, 0.0))
        eb.tail = Vector((0.0, 0.0, max(float(taille_racine[1]) / 2, LONGUEUR_MIN * 4)))
        eb.use_deform = False
        for enfant in ordre:
            joint = joints[enfant]
            _, position = _cframe(joint["Repere"])
            tete = _vers_blender(position)
            direction = Vector((0.0, 0.0, 0.3))
            if enfant in parties:
                _, centre = _cframe(parties[enfant]["CFrame"])
                d = _vers_blender(centre) - tete
                if d.length > LONGUEUR_MIN:
                    direction = d * 2
            eb = os_edit.new(enfant)
            eb.head = tete
            eb.tail = tete + direction
            eb.parent = os_edit[joint["Parent"]]
            eb.use_connect = False
    finally:
        _mode(obj, "OBJECT")
    # Pas de référence EditBone après la sortie du mode Édition (doc info_gotchas_armatures_and_bones).

    for enfant in ordre:
        rot, _ = _cframe(joints[enfant]["Repere"])
        donnees.bones[enfant]["roblox_repere"] = [rot[i][j] for i in range(3) for j in range(3)]

    crees = []
    if temoins:
        for nom_partie, partie in parties.items():
            if nom_partie == racine or nom_partie not in donnees.bones:
                continue
            rot, position = _cframe(partie["CFrame"])
            sx, sy, sz = (float(t) / 2 for t in partie["Taille"])
            sommets = []
            for i in range(8):
                local = Vector((sx if i & 4 else -sx, sy if i & 2 else -sy, sz if i & 1 else -sz))
                sommets.append(_vers_blender(rot @ local + position))
            mesh = bpy.data.meshes.new("Temoin_" + nom_partie)
            mesh.from_pydata([tuple(v) for v in sommets], [], FACES_CUBE)
            mesh.update()
            temoin = bpy.data.objects.new("Temoin_" + nom_partie, mesh)
            collection.objects.link(temoin)
            bone = donnees.bones[nom_partie]
            temoin.parent = obj
            temoin.parent_type = "BONE"
            temoin.parent_bone = nom_partie
            # Parent d'os = queue de l'os (pose de repos) : l'inverse garde les sommets à leur place.
            parent_repos = obj.matrix_world @ bone.matrix_local @ Matrix.Translation((0.0, bone.length, 0.0))
            temoin.matrix_parent_inverse = parent_repos.inverted()
            temoin.matrix_basis = Matrix.Identity(4)
            crees.append(temoin.name)

    avant = (scene.unit_settings.system, scene.render.fps, scene.render.fps_base)
    scene.unit_settings.system = "NONE"
    scene.render.fps = 30
    scene.render.fps_base = 1.0
    bpy.context.view_layer.objects.active = obj

    return {
        "armature": obj.name,
        "os": [racine] + ordre,
        "temoins": crees,
        "scene_avant": {"unites": avant[0], "fps": avant[1], "fps_base": avant[2]},
        "scene": {"unites": "NONE", "fps": 30},
    }
