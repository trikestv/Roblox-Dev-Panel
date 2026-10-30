# exporter_luau.py : exporte un mesh low-poly en ModuleScript de données (format DonneesMaillage v1), que
# Script Sync pousse dans Studio sans aucun clic ; kit/Modele3D/MeshDepuisDonnees.luau le reconstruit en
# EditableMesh puis en MeshPart. Pipeline secondaire : aperçu en Edit et décor construit côté client.
# Pour un asset persistant, répliqué, avec collisions serveur : exporter_fbx.py + File > Import.
#
# Exécution par Claude (MCP Blender, outil execute_blender_code) :
#   import runpy, json
#   m = runpy.run_path(r"<RACINE_PANEL>/kit/blender/modele/exporter_luau.py")
#   chemin = m["chemin_module"](r"<RACINE_PANEL>", "<Jeu>", "Caisse")
#   print(json.dumps(m["exporter_luau"]("Caisse", chemin), ensure_ascii=False))
# Repli si runpy est refusé : coller tout ce fichier puis l'appel dans le même code.
#
# Prérequis : Blender 5.2 ; objet nettoyé (nettoyer.nettoyer_tout) ; dossier du jeu lié par Script Sync.
# Le fichier est écrit par Blender (pas par l'outil Write de Claude) : le hook StyLua/Selene ne le voit pas, c'est
# voulu (une seule ligne base64 par champ).
#
# Format (little-endian, base64) : positions f32 x3 par sommet (studs, axes Roblox, centrées sur la boîte) ;
# indices u16 x3 par triangle (base 0, ordre anti-horaire = face avant) ; couleurs u8 RGB par triangle ('face')
# ou par coin ('coin'), sRGB ; normales i8 x3 par coin (x127) ; uvs f32 x2 par coin (v inversé : 1 - v).
# Axes : Blender (x, y, z) -> Roblox (-x, z, y), rotation propre : l'ordre des sommets reste valable.

import base64
import datetime
import os
import re
import struct

import bpy

TRIANGLES_MAX = 20000  # [EditableMesh.yaml Limitations] 20 000 triangles
SOMMETS_MAX = 60000  # [EditableMesh.yaml Limitations] 60 000 sommets
TRIANGLES_CONSEILLES = 5000  # choix du kit : budgets mémoire client non chiffrés (EditableMesh.yaml)
OCTETS_MAX_DEFAUT = 200_000  # choix du kit : taille de source de ModuleScript non documentée


def _vers_roblox(x, y, z):
    return (-x, z, y)


def _b64(format_struct, valeurs):
    if not valeurs:
        return ""
    return base64.b64encode(struct.pack("<" + format_struct * (len(valeurs) // len(format_struct)), *valeurs)).decode("ascii")


def _nom_module(nom):
    propre = re.sub(r"_+", "_", re.sub(r"[^A-Za-z0-9_]+", "_", str(nom))).strip("_")
    if not propre or propre[0].isdigit():
        propre = "Mesh_" + propre
    return propre[:60]


def chemin_module(racine_panel, jeu, nom):
    """jeux/<Jeu>/ReplicatedStorage/Modeles3D/<Nom>.luau : ModuleScript ReplicatedStorage.Modeles3D.<Nom>."""
    return os.path.join(racine_panel, "jeux", jeu, "ReplicatedStorage", "Modeles3D", _nom_module(nom) + ".luau")


def _octet(v):
    return max(0, min(255, int(round(v * 255))))


def _i8(v):
    return max(-127, min(127, int(round(v * 127))))


def _attribut_couleur(me, nom_attribut):
    if nom_attribut:
        attr = me.color_attributes.get(nom_attribut)
        if attr is None:
            raise ValueError("Attribut couleur introuvable : " + nom_attribut)
        return attr
    return me.color_attributes.active_color


def exporter_luau(nom_objet, chemin, couleurs="auto", attribut_couleur=None, normales=False, uvs=False,
                  ombrage="auto", octets_max=OCTETS_MAX_DEFAUT, ecraser=True):
    """Écrit le module de données d'un objet mesh (modificateurs appliqués, rotation/échelle du monde appliquées,
    origine de l'objet = pivot). couleurs : 'auto', 'face', 'coin' ou None ; ombrage : 'auto', 'plat', 'lisse'
    (ignoré si normales=True). Le champ nom vaut le nom du fichier, donc du ModuleScript sous Script Sync :
    SuivreAncres retrouve le module par ce nom (attribut Maillage). Lève une erreur au-delà des limites
    EditableMesh ou de octets_max."""
    if couleurs not in ("auto", "face", "coin", None):
        raise ValueError("couleurs : 'auto', 'face', 'coin' ou None")
    if ombrage not in ("auto", "plat", "lisse"):
        raise ValueError("ombrage : 'auto', 'plat' ou 'lisse'")
    obj = bpy.data.objects.get(nom_objet)
    if obj is None or obj.type != "MESH":
        raise ValueError("Objet mesh introuvable : " + str(nom_objet))
    chemin = os.path.abspath(bpy.path.abspath(chemin))
    if not chemin.endswith(".luau") or chemin.endswith((".server.luau", ".client.luau", ".local.luau")):
        raise ValueError("Le chemin doit finir par <Nom>.luau (ModuleScript) : " + chemin)
    if os.path.exists(chemin) and not ecraser:
        raise ValueError("Fichier existant (ecraser=False) : " + chemin)
    nom_module = os.path.splitext(os.path.basename(chemin))[0]
    if _nom_module(nom_module) != nom_module:
        raise ValueError(
            f"Nom de fichier « {nom_module} » : utiliser {_nom_module(nom_module)}.luau (chemin_module), le champ nom"
            " doit être égal au nom du ModuleScript"
        )
    avert = []
    if obj.mode == "EDIT":
        obj.update_from_editmode()

    depsgraph = bpy.context.evaluated_depsgraph_get()
    evalue = obj.evaluated_get(depsgraph)
    me = evalue.to_mesh(preserve_all_data_layers=True, depsgraph=depsgraph)
    try:
        me.calc_loop_triangles()
        tris = me.loop_triangles
        nb_tris = len(tris)
        if nb_tris == 0:
            raise ValueError(nom_objet + " : aucun triangle")
        if nb_tris > TRIANGLES_MAX:
            raise ValueError(f"{nb_tris} triangles > {TRIANGLES_MAX} (limite EditableMesh) : décimer ou passer en FBX")
        if nb_tris > TRIANGLES_CONSEILLES:
            avert.append(f"{nb_tris} triangles : lourd pour un EditableMesh client (viser <= {TRIANGLES_CONSEILLES}).")

        lineaire = obj.matrix_world.to_3x3()
        normale_m = lineaire.inverted_safe().transposed()
        # Échelle négative (déterminant < 0) : la géométrie est en miroir, on inverse l'ordre des coins pour
        # garder l'anti-horaire = face avant. Ordre appliqué partout (indices, couleurs, normales, UV).
        ordre = (0, 2, 1) if lineaire.determinant() < 0 else (0, 1, 2)
        if ordre[1] == 2:
            avert.append("Échelle négative sur l'objet : ordre des coins inversé à l'export (appliquer l'échelle).")

        # Sommets réellement utilisés, renumérotés dans l'ordre d'apparition.
        remap = {}
        positions = []
        for t in tris:
            for k in ordre:
                vi = t.vertices[k]
                if vi not in remap:
                    remap[vi] = len(remap)
                    p = lineaire @ me.vertices[vi].co
                    positions.append(_vers_roblox(p.x, p.y, p.z))
        nb_sommets = len(positions)
        if nb_sommets > SOMMETS_MAX:
            raise ValueError(f"{nb_sommets} sommets > {SOMMETS_MAX} (limite EditableMesh)")
        mini = [min(p[i] for p in positions) for i in range(3)]
        maxi = [max(p[i] for p in positions) for i in range(3)]
        centre = [(mini[i] + maxi[i]) / 2 for i in range(3)]
        taille = [maxi[i] - mini[i] for i in range(3)]
        valeurs_pos = []
        for p in positions:
            valeurs_pos.extend((p[0] - centre[0], p[1] - centre[1], p[2] - centre[2]))
        indices = []
        for t in tris:
            indices.extend(remap[t.vertices[k]] for k in ordre)

        champs = {}
        attr = _attribut_couleur(me, attribut_couleur) if couleurs else None
        if couleurs and attr is None:
            avert.append("Aucun attribut couleur : export sans couleurs (MeshPart blanc).")
        if attr is not None:
            par_point = attr.domain == "POINT"
            if attr.domain not in ("POINT", "CORNER"):
                raise ValueError("Attribut couleur sur le domaine " + attr.domain + " : POINT ou CORNER attendu")

            def coin(t, k):
                index = t.vertices[k] if par_point else t.loops[k]
                c = attr.data[index].color_srgb
                return (_octet(c[0]), _octet(c[1]), _octet(c[2]))

            coins = [[coin(t, k) for k in ordre] for t in tris]
            mode = couleurs
            if mode == "auto":
                uniformes = all(c[0] == c[1] == c[2] for c in coins)
                mode = "face" if uniformes else "coin"
            valeurs = []
            if mode == "face":
                for c in coins:
                    valeurs.extend(int(round(sum(cc[i] for cc in c) / 3)) for i in range(3))
            else:
                for c in coins:
                    for cc in c:
                        valeurs.extend(cc)
            champs["modeCouleurs"] = mode
            champs["couleurs"] = base64.b64encode(bytes(valeurs)).decode("ascii")

        if normales:
            valeurs = []
            normales_coins = me.corner_normals
            if len(normales_coins) == 0:
                raise ValueError("corner_normals vide : impossible d'exporter les normales")
            for t in tris:
                for k in ordre:
                    li = t.loops[k]
                    n = (normale_m @ normales_coins[li].vector).normalized()
                    r = _vers_roblox(n.x, n.y, n.z)
                    valeurs.extend((_i8(r[0]), _i8(r[1]), _i8(r[2])))
            champs["normales"] = _b64("b", valeurs)
        else:
            if ombrage == "auto":
                lisses = sum(1 for p in me.polygons if p.use_smooth)
                ombrage = "lisse" if lisses * 2 > len(me.polygons) else "plat"
            champs["ombrage"] = ombrage

        if uvs:
            couche = me.uv_layers.active
            if couche is None:
                avert.append("uvs=True mais aucune couche UV : ignoré.")
            else:
                valeurs = []
                for t in tris:
                    for k in ordre:
                        uv = couche.data[t.loops[k]].uv
                        valeurs.extend((uv[0], 1.0 - uv[1]))
                champs["uvs"] = _b64("f", valeurs)
    finally:
        evalue.to_mesh_clear()

    pivot = [-centre[0], -centre[1], -centre[2]]
    lignes = [
        "--!strict",
        f"-- Généré par kit/blender/modele/exporter_luau.py depuis l'objet Blender « {obj.name} »"
        f" ({os.path.basename(bpy.data.filepath) or 'fichier non enregistré'}), le {datetime.date.today().isoformat()}.",
        "-- Ne pas éditer : relancer l'export. Format DonneesMaillage v1 (kit/Modele3D/Types.luau).",
        "return {",
        "\tversion = 1,",
        f'\tnom = "{nom_module}",',
        f"\tnbSommets = {nb_sommets},",
        f"\tnbTriangles = {nb_tris},",
        "\ttaille = Vector3.new({:.4f}, {:.4f}, {:.4f}),".format(*taille),
        "\tpivot = Vector3.new({:.4f}, {:.4f}, {:.4f}),".format(*pivot),
    ]
    for cle in ("ombrage", "modeCouleurs"):
        if cle in champs:
            lignes.append(f'\t{cle} = "{champs[cle]}",')
    lignes.append(f'\tpositions = "{_b64("fff", valeurs_pos)}",')
    lignes.append(f'\tindices = "{_b64("HHH", indices)}",')
    for cle in ("couleurs", "normales", "uvs"):
        if cle in champs:
            lignes.append(f'\t{cle} = "{champs[cle]}",')
    lignes.append("}")
    texte = "\n".join(lignes) + "\n"
    octets = len(texte.encode("utf-8"))
    if octets > octets_max:
        raise ValueError(
            f"Module de {octets} octets > {octets_max} : réduire (nettoyer.decimer, couleurs='face', sans uvs/normales)"
            " ou passer par exporter_fbx.py"
        )
    os.makedirs(os.path.dirname(chemin), exist_ok=True)
    with open(chemin, "w", encoding="utf-8", newline="\n") as fichier:
        fichier.write(texte)
    return {
        "chemin": chemin,
        "module": nom_module,
        "octets": octets,
        "nbSommets": nb_sommets,
        "nbTriangles": nb_tris,
        "taille_studs": [round(v, 3) for v in taille],
        "pivot": [round(v, 3) for v in pivot],
        "champs": sorted(champs.keys()),
        "avertissements": avert,
    }
