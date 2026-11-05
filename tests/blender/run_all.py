# run_all.py : tests réels des scripts Blender du kit (kit/blender/modele, kit/blender/animation) dans bpy 5.2
# (Blender en module Python, sans interface). Chaque script est chargé comme le font les skills
# (runpy.run_path) et ses fonctions publiques sont appelées avec leurs vraies signatures.
#
# Lancement : python tests/blender/run_all.py   (pip install -r tests/blender/requirements.txt, Python 3.13)
# Sortie : un rapport par test, un tableau récapitulatif, code 1 au moindre échec (0 si tout passe).
# Chaque test est isolé : un échec n'arrête pas les autres ; un test dont le prérequis a échoué est « SAUTÉ ».

import base64
import json
import math
import os
import re
import runpy
import struct
import sys
import tempfile
import traceback
from pathlib import Path

RACINE = Path(__file__).resolve().parents[2]
KIT_BLENDER = RACINE / "kit" / "blender"
FIXTURES = Path(__file__).resolve().parent / "fixtures"
TYPES_MODELE3D = RACINE / "kit" / "Modele3D" / "Types.luau"
MESH_DEPUIS_DONNEES = RACINE / "kit" / "Modele3D" / "MeshDepuisDonnees.luau"

try:
    import bpy  # doit précéder bmesh : c'est bpy qui l'enregistre
    import bmesh
    from mathutils import Matrix, Vector
except ImportError as erreur:
    print(f"ERREUR : module bpy introuvable ({erreur}). Installer bpy==5.2.3 sous Python 3.13.")
    sys.exit(2)

TOL_STUD = 1e-3  # positions (studs)
TOL_ROT = 1e-3  # composantes de matrice de rotation

RESULTATS = []  # (groupe, nom, statut, détail)
CONTEXTE = {}  # résultats partagés entre tests (clé -> valeur), absents si le test a échoué


class Saute(Exception):
    pass


def verifier(condition, message):
    if not condition:
        raise AssertionError(message)


def proche(a, b, tol):
    return abs(float(a) - float(b)) <= tol


def kit(*noms):
    """Modules du groupe modèle (après la préparation de scène), dans l'ordre demandé."""
    m = exiger("modele", "scene_modele")[0]
    return [m[n] for n in noms]


def exiger(*cles):
    manquantes = [c for c in cles if c not in CONTEXTE]
    if manquantes:
        raise Saute("prérequis en échec : " + ", ".join(manquantes))
    return [CONTEXTE[c] for c in cles]


def test(groupe, nom, fonction):
    """Exécute un test isolé ; renvoie sa valeur (ou None) et consigne le résultat."""
    print(f"\n--- [{groupe}] {nom}")
    try:
        valeur = fonction()
    except Saute as raison:
        RESULTATS.append((groupe, nom, "SAUTÉ", str(raison)))
        print("    SAUTÉ :", raison)
        return None
    except Exception as erreur:  # noqa: BLE001 - tout échec doit être consigné
        detail = f"{type(erreur).__name__}: {erreur}"
        RESULTATS.append((groupe, nom, "ÉCHEC", detail))
        print("    ÉCHEC :", detail)
        traceback.print_exc()
        return None
    RESULTATS.append((groupe, nom, "OK", valeur if isinstance(valeur, str) else ""))
    print("    OK", ("- " + valeur) if isinstance(valeur, str) else "")
    return valeur


def charger(relatif):
    """Comme les skills : runpy.run_path sur le fichier du kit, renvoie ses globales."""
    chemin = KIT_BLENDER / relatif
    verifier(chemin.is_file(), f"fichier absent : {chemin}")
    return runpy.run_path(str(chemin))


def json_ok(valeur, quoi):
    try:
        json.dumps(valeur, ensure_ascii=False)
    except (TypeError, ValueError) as erreur:
        raise AssertionError(f"{quoi} non sérialisable en JSON : {erreur}") from erreur


# --- Scène -------------------------------------------------------------------------------------------------------


def activer_fbx():
    import addon_utils

    _, charge = addon_utils.check("io_scene_fbx")
    if not charge:
        addon_utils.enable("io_scene_fbx", default_set=True)
    try:
        bpy.ops.export_scene.fbx.get_rna_type()
    except Exception as erreur:  # noqa: BLE001 - KeyError si l'opérateur n'est pas enregistré
        raise AssertionError("opérateur export_scene.fbx indisponible (add-on io_scene_fbx)") from erreur


def scene_vierge():
    """Scène vide (factory settings), repli : purge manuelle des données."""
    try:
        bpy.ops.wm.read_factory_settings(use_empty=True)
    except Exception as erreur:  # noqa: BLE001
        print("    (read_factory_settings refusé, purge manuelle :", erreur, ")")
        for collection in (bpy.data.objects, bpy.data.meshes, bpy.data.armatures, bpy.data.actions,
                           bpy.data.materials, bpy.data.collections):
            for bloc in list(collection):
                collection.remove(bloc)
    activer_fbx()
    verifier(len(bpy.data.objects) == 0, "la scène n'est pas vide")


def sommets_monde(obj):
    bpy.context.view_layer.update()
    return [obj.matrix_world @ v.co for v in obj.data.vertices]


def memes_points(a, b, tol=1e-4):
    return len(a) == len(b) and all((p - q).length <= tol for p, q in zip(a, b))


def matrices_proches(a, b, tol=1e-5):
    return all(abs(a[i][j] - b[i][j]) <= tol for i in range(4) for j in range(4))


def triangles(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


# --- Modèles -----------------------------------------------------------------------------------------------------

# nom de test -> (appel, nom d'objet, contrôle des dimensions {x, y_hauteur, z} : (min, max))
GENERATEURS = {
    "caisse": (lambda g: g["caisse"]("Caisse", largeur=4, hauteur=4, profondeur=4, remplacer=True),
               {"x": (3.99, 4.01), "y_hauteur": (3.99, 4.01), "z": (3.99, 4.01)}),
    "baril": (lambda g: g["baril"]("Baril", rayon=1.5, hauteur=4, remplacer=True),
              {"x": (3.0, 3.6), "y_hauteur": (3.99, 4.01), "z": (3.0, 3.6)}),
    "rocher": (lambda g: g["rocher"]("Rocher", taille=4, subdivisions=2, graine=3, remplacer=True),
               {"x": (2.0, 4.01), "y_hauteur": (2.39, 2.41), "z": (2.0, 4.01)}),
    "arbre feuillu": (lambda g: g["arbre"]("Feuillu", hauteur=10, style="feuillu", touffes=3, remplacer=True),
                      {"x": (3.0, 12.0), "y_hauteur": (8.5, 11.5), "z": (3.0, 12.0)}),
    "arbre sapin": (lambda g: g["arbre"]("Sapin", hauteur=10, style="sapin", remplacer=True),
                    {"x": (3.0, 7.0), "y_hauteur": (9.9, 10.1), "z": (3.0, 7.0)}),
    "cloture": (lambda g: g["cloture"]("Cloture", longueur=12, hauteur=3, remplacer=True),
                {"x": (11.99, 12.01), "y_hauteur": (3.0, 3.5), "z": (0.3, 1.0)}),
    "pilier": (lambda g: g["pilier"]("Pilier", hauteur=8, rayon=0.8, remplacer=True),
               {"x": (2.07, 2.09), "y_hauteur": (7.99, 8.01), "z": (2.07, 2.09)}),
    "mur plein": (lambda g: g["mur"]("Mur", longueur=12, hauteur=8, epaisseur=1, remplacer=True),
                  {"x": (11.99, 12.01), "y_hauteur": (7.99, 8.01), "z": (0.99, 1.01)}),
    "mur avec porte": (lambda g: g["mur"]("MurPorte", ouverture="porte", hauteur_ouverture=7, remplacer=True),
                       {"x": (11.99, 12.01), "y_hauteur": (7.99, 8.01), "z": (0.99, 1.01)}),
    "mur avec fenêtre": (lambda g: g["mur"]("MurFenetre", ouverture="fenetre", hauteur_ouverture=3, remplacer=True),
                         {"x": (11.99, 12.01), "y_hauteur": (7.99, 8.01), "z": (0.99, 1.01)}),
}


def tests_modele():
    groupe = "modèle"
    mods = {}

    def chargement():
        for nom in ("generateurs", "nettoyer", "inspecter", "exporter_fbx", "exporter_luau"):
            mods[nom] = charger(f"modele/{nom}.py")
        CONTEXTE["modele"] = mods
        return ", ".join(sorted(mods))

    test(groupe, "chargement des scripts (runpy)", chargement)

    def preparation():
        exiger("modele")
        scene_vierge()
        r = mods["nettoyer"]["configurer_scene"]()
        verifier(r["apres"]["systeme"] == "NONE", "configurer_scene : Unit System attendu NONE")
        verifier(bpy.context.scene.unit_settings.system == "NONE", "Unit System non appliqué")
        CONTEXTE["scene_modele"] = True
        return f"Blender {bpy.app.version_string}"

    test(groupe, "scène vierge + nettoyer.configurer_scene", preparation)

    for nom_test, (appel, attendu) in GENERATEURS.items():
        def generer(appel=appel, attendu=attendu, nom_test=nom_test):
            m = exiger("modele", "scene_modele")[0]
            gen, insp = m["generateurs"], m["inspecter"]
            r = appel(gen)
            json_ok(r, "rapport du générateur")
            obj = bpy.data.objects.get(r["nom"])
            verifier(obj is not None and obj.type == "MESH", f"objet {r['nom']} absent")
            n = triangles(obj)
            verifier(n == r["triangles"], f"triangles du rapport {r['triangles']} != mesh {n}")
            verifier(0 < n < 20000, f"{n} triangles (attendu 1..19999)")
            dims = r["dimensions_studs"]
            for axe, (mini, maxi) in attendu.items():
                verifier(mini <= dims[axe] <= maxi, f"dimension {axe} = {dims[axe]} hors de [{mini}, {maxi}]")
            bpy.context.view_layer.update()  # bornes à jour avant obj.dimensions
            d = obj.dimensions
            verifier(proche(d.x, dims["x"], 0.01) and proche(d.z, dims["y_hauteur"], 0.01),
                     f"obj.dimensions {tuple(round(v, 3) for v in d)} != rapport {dims}")
            verifier(len(obj.data.materials) == 1, "un seul matériau attendu")
            verifier("Col" in obj.data.color_attributes, "attribut couleur 'Col' absent")
            verifier(len(obj.data.uv_layers) == 1, "une seule couche UV attendue")
            verifier(all(p.loop_total <= 4 for p in obj.data.polygons), "n-gons restants")
            zs = [v.co.z for v in obj.data.vertices]
            verifier(proche(min(zs), 0.0, 1e-4), f"origine pas en bas (z min local = {min(zs):.4f})")
            rapport = insp["inspecter"]([obj.name])["objets"][0]
            topo = rapport["topologie"]
            verifier(topo["etanche"], f"mesh non étanche : {topo}")
            verifier(topo["volume_signe"] is not None and topo["volume_signe"] > 0,
                     f"volume signé {topo['volume_signe']} (normales vers l'intérieur ?)")
            CONTEXTE["gen:" + nom_test] = r
            return f"{n} triangles, {dims['x']} x {dims['y_hauteur']} x {dims['z']} studs"

        test(groupe, f"generateurs.{nom_test}", generer)

    def mur_ouverture():
        plein, porte, fenetre = exiger("gen:mur plein", "gen:mur avec porte", "gen:mur avec fenêtre")
        verifier(porte["triangles"] > plein["triangles"], "la porte n'ajoute aucune face")
        verifier(fenetre["triangles"] > porte["triangles"], "la fenêtre devrait avoir plus de faces que la porte")
        try:
            exiger("modele")[0]["generateurs"]["mur"]("MurInvalide", ouverture="porte", hauteur_ouverture=9,
                                                      remplacer=True)
        except ValueError:
            return f"plein {plein['triangles']}, porte {porte['triangles']}, fenêtre {fenetre['triangles']} triangles"
        raise AssertionError("ouverture plus haute que le mur acceptée")

    test(groupe, "generateurs.mur : ouvertures et validation", mur_ouverture)

    def constructeur():
        gen = exiger("modele", "scene_modele")[0]["generateurs"]
        verifier("Constructeur" in gen and "creer_objet" in gen, "Constructeur/creer_objet non exportés")
        k = gen["Constructeur"]()
        k.boite(0, 0, 0, 2, 2, 2, gen["couleur"]("#C83232"))
        k.revolution([(0.5, 2.0), (0.0, 3.0)], 6, [gen["couleur"]((0.2, 0.4, 0.8))])
        r = gen["creer_objet"](k, "Sur mesure 01", remplacer=True)
        verifier(r["nom"] == "Sur_mesure_01", f"nom ASCII attendu Sur_mesure_01, reçu {r['nom']}")
        verifier(r["triangles"] == 12 + 6 + 4, f"{r['triangles']} triangles (attendu 22 : boîte 12 + cône 6 + base 4)")
        try:
            gen["caisse"]("Sur_mesure_01")
        except ValueError:
            pass
        else:
            raise AssertionError("remplacer=False n'a pas refusé un nom existant")
        return f"{r['triangles']} triangles"

    test(groupe, "generateurs.Constructeur + creer_objet", constructeur)

    def galerie():
        gen = exiger("modele", "scene_modele")[0]["generateurs"]
        r = gen["galerie"]()
        json_ok(r, "rapport galerie")
        verifier(len(r["objets"]) == 9, f"{len(r['objets'])} objets (attendu 9)")
        verifier(all(bpy.data.objects.get(o["nom"]) for o in r["objets"]), "objet de galerie manquant")
        return f"{r['triangles']} triangles au total"

    test(groupe, "generateurs.galerie", galerie)

    def inspection():
        insp = exiger("modele", "gen:caisse", "gen:baril")[0]["inspecter"]
        r = insp["inspecter"](["Caisse", "Baril"])
        json_ok(r, "inspecter(['Caisse', 'Baril'])")
        verifier(r["total"]["objets"] == 2 and r["total"]["meshes"] == 2, f"total inattendu : {r['total']}")
        verifier(r["scene"]["avertissements"] == [], f"avertissements de scène : {r['scene']['avertissements']}")
        caisse = r["objets"][0]
        for cle in ("triangles", "topologie", "uv", "materiaux", "couleurs", "dimensions_studs_roblox"):
            verifier(cle in caisse, f"clé {cle} absente du rapport")
        verifier(caisse["origine_en_bas_au_centre"], "Caisse : origine pas en bas au centre")
        tout = insp["inspecter"](None)
        json_ok(tout, "inspecter(None)")
        verifier(tout["total"]["objets"] == len(bpy.context.scene.objects), "inspecter(None) : objets manquants")
        texte = insp["resume"](["Caisse", "Baril"])
        verifier(isinstance(texte, str) and len(texte.splitlines()) == 2, f"resume inattendu : {texte!r}")
        try:
            insp["inspecter"](["Inexistant"])
        except ValueError:
            pass
        else:
            raise AssertionError("objet inexistant accepté")
        return f"{tout['total']['objets']} objets, {tout['total']['triangles']} triangles"

    test(groupe, "inspecter.inspecter + resume", inspection)

    def transformations():
        gen, net, insp = kit("generateurs", "nettoyer", "inspecter")
        gen["caisse"]("N_Transfo", largeur=2, hauteur=3, profondeur=4, remplacer=True)
        obj = bpy.data.objects["N_Transfo"]
        obj.location = (1.0, 2.0, 3.0)
        obj.rotation_euler = (0.3, 0.2, 0.5)
        obj.scale = (2.0, 1.5, 0.5)
        avant = sommets_monde(obj)
        r = net["appliquer_transformations"](["N_Transfo"])
        json_ok(r, "rapport")
        apres = sommets_monde(obj)
        verifier(memes_points(avant, apres), "la géométrie a bougé dans le monde")
        verifier(all(proche(s, 1.0, 1e-5) for s in obj.scale), f"échelle {tuple(obj.scale)} != 1")
        verifier(all(proche(a, 0.0, 1e-5) for a in obj.rotation_euler), "rotation non appliquée")
        verifier((obj.location - Vector((1.0, 2.0, 3.0))).length < 1e-5, "position modifiée (position=False)")
        # Échelle négative : normales retournées pour rester vers l'extérieur.
        obj.scale = (-1.0, 1.0, 1.0)
        r = net["appliquer_transformations"](["N_Transfo"])
        verifier(r["objets"][0]["normales_retournees"], "échelle négative : normales_retournees attendu")
        vol = insp["inspecter"](["N_Transfo"])["objets"][0]["topologie"]["volume_signe"]
        verifier(vol is not None and vol > 0, f"volume {vol} après échelle négative (attendu > 0)")
        try:
            obj.rotation_euler = (0.0, 0.0, 0.4)
            obj.scale = (1.0, 2.0, 1.0)
            net["appliquer_transformations"](["N_Transfo"], rotation=True, echelle=False)
        except ValueError:
            pass
        else:
            raise AssertionError("rotation seule + échelle non uniforme acceptée")
        return "géométrie conservée, échelle négative gérée"

    test(groupe, "nettoyer.appliquer_transformations", transformations)

    def fusion():
        gen, net = kit("generateurs", "nettoyer")
        k = gen["Constructeur"]()
        c = gen["couleur"]((200, 40, 40))
        k.face([k.sommet(0, 0, 0), k.sommet(1, 0, 0), k.sommet(1, 0, 1), k.sommet(0, 0, 1)], c)
        k.face([k.sommet(1, 0, 0), k.sommet(2, 0, 0), k.sommet(2, 0, 1), k.sommet(1, 0, 1)], c)
        gen["creer_objet"](k, "N_Fusion", remplacer=True)
        r = net["fusionner_sommets"](["N_Fusion"])
        o = r["objets"][0]
        verifier(o["sommets_avant"] == 8 and o["sommets_apres"] == 6, f"fusion : {o} (attendu 8 -> 6)")
        return "8 -> 6 sommets"

    test(groupe, "nettoyer.fusionner_sommets", fusion)

    def normales():
        gen, net, insp = kit("generateurs", "nettoyer", "inspecter")
        k = gen["Constructeur"]()
        k.boite(0, 0, 0, 2, 2, 2, gen["couleur"]("#808080"))
        gen["creer_objet"](k, "N_Normales", remplacer=True)
        me = bpy.data.objects["N_Normales"].data
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        bm.to_mesh(me)
        bm.free()
        me.update()

        def volume():
            return insp["inspecter"](["N_Normales"])["objets"][0]["topologie"]["volume_signe"]

        verifier(volume() < 0, "préparation : normales non retournées")
        net["recalculer_normales"](["N_Normales"])
        verifier(volume() > 0, "recalculer_normales : normales toujours vers l'intérieur")
        net["recalculer_normales"](["N_Normales"], interieur=True)
        verifier(volume() < 0, "recalculer_normales(interieur=True) : normales non retournées")
        net["recalculer_normales"](["N_Normales"])
        return f"volume {volume()}"

    test(groupe, "nettoyer.recalculer_normales", normales)

    def triangulation():
        gen, net = kit("generateurs", "nettoyer")
        r_gen = gen["mur"]("N_Tri", ouverture="fenetre", hauteur_ouverture=3, remplacer=True)
        obj = bpy.data.objects["N_Tri"]
        verifier(any(p.loop_total == 4 for p in obj.data.polygons), "préparation : aucun quad à trianguler")
        r = net["trianguler"](["N_Tri"])
        verifier(all(p.loop_total == 3 for p in obj.data.polygons), "polygones non triangulaires restants")
        verifier(r["objets"][0]["triangles"] == r_gen["triangles"],
                 f"{r['objets'][0]['triangles']} triangles après, {r_gen['triangles']} attendus")
        return f"{r['objets'][0]['faces_avant']} faces -> {r['objets'][0]['triangles']} triangles"

    test(groupe, "nettoyer.trianguler", triangulation)

    def origine():
        gen, net, insp = kit("generateurs", "nettoyer", "inspecter")
        gen["caisse"]("N_Origine", remplacer=True)
        obj = bpy.data.objects["N_Origine"]
        obj.data.transform(Matrix.Translation((3.0, -2.0, 5.0)))
        obj.location = (1.0, 1.0, 1.0)
        avant = sommets_monde(obj)
        net["definir_origine"](["N_Origine"], mode="BASE")
        verifier(memes_points(avant, sommets_monde(obj)), "definir_origine a déplacé la géométrie")
        verifier(insp["inspecter"](["N_Origine"])["objets"][0]["origine_en_bas_au_centre"],
                 "origine pas en bas au centre après BASE")
        net["definir_origine"](["N_Origine"], mode="BASE", placer_a_zero=True)
        verifier(obj.location.length < 1e-6, f"placer_a_zero : position {tuple(obj.location)}")
        zs = [p.z for p in sommets_monde(obj)]
        verifier(proche(min(zs), 0.0, 1e-4), f"base à z={min(zs):.4f} après placer_a_zero")
        net["definir_origine"](["N_Origine"], mode="CENTRE")
        bpy.context.view_layer.update()
        mini, maxi = (min(p.z for p in sommets_monde(obj)), max(p.z for p in sommets_monde(obj)))
        verifier(proche(obj.matrix_world.translation.z, (mini + maxi) / 2, 1e-4), "CENTRE : origine pas au centre")
        return "BASE, placer_a_zero, CENTRE"

    test(groupe, "nettoyer.definir_origine", origine)

    def decimation():
        gen, net = kit("generateurs", "nettoyer")
        gen["rocher"]("N_Decimer", subdivisions=3, remplacer=True)
        r = net["decimer"](["N_Decimer"], ratio=0.5)["objets"][0]
        verifier(r["triangles_apres"] < r["triangles_avant"], f"decimer sans effet : {r}")
        verifier(not bpy.data.objects["N_Decimer"].modifiers, "modificateur Decimate resté dans la pile")
        return f"{r['triangles_avant']} -> {r['triangles_apres']} triangles"

    test(groupe, "nettoyer.decimer", decimation)

    def tout():
        gen, net, insp = kit("generateurs", "nettoyer", "inspecter")
        gen["baril"]("N_Tout", remplacer=True)
        obj = bpy.data.objects["N_Tout"]
        obj.name = "Baril spécial à vin"
        obj.location = (5.0, 0.0, 2.0)
        obj.rotation_euler = (0.0, 0.0, 0.7)
        obj.scale = (1.2, 1.2, 1.2)
        obj.modifiers.new("Kit_Test", "TRIANGULATE")
        r = net["nettoyer_tout"](["Baril spécial à vin"], triangles=True)
        json_ok(r, "rapport nettoyer_tout")
        verifier(r["noms_finaux"] == ["Baril_special_a_vin"], f"noms finaux {r['noms_finaux']}")
        obj = bpy.data.objects.get("Baril_special_a_vin")
        verifier(obj is not None, "objet renommé introuvable")
        verifier(obj.data.name == "Baril_special_a_vin", f"mesh non renommé : {obj.data.name}")
        verifier(not obj.modifiers, "modificateurs non appliqués")
        rapport = insp["inspecter"]([obj.name])["objets"][0]
        t = rapport["transformations"]
        verifier(t["rotation_appliquee"] and t["echelle_appliquee"] and t["a_l_origine"], f"transformations : {t}")
        verifier(rapport["origine_en_bas_au_centre"], "origine pas en bas au centre")
        verifier(rapport["quads"] == 0 and rapport["ngons"] == 0, "triangulation incomplète")
        verifier(rapport["topologie"]["etanche"], f"mesh non étanche après nettoyage : {rapport['topologie']}")
        return f"{rapport['triangles']} triangles, {len(rapport['avertissements'])} avertissement(s)"

    test(groupe, "nettoyer.nettoyer_tout", tout)

    dossier = Path(tempfile.mkdtemp(prefix="kit_blender_"))

    def export_fbx():
        fbx = exiger("modele", "gen:caisse", "gen:baril")[0]["exporter_fbx"]
        caisse, baril = bpy.data.objects["Caisse"], bpy.data.objects["Baril"]
        baril.location = (6.0, 0.0, 0.0)
        bpy.context.view_layer.update()
        positions = [caisse.matrix_world.copy(), baril.matrix_world.copy()]
        chemin = dossier / "assets" / "Props.fbx"
        r = fbx["exporter_fbx"](["Caisse", "Baril"], str(chemin))
        json_ok(r, "rapport exporter_fbx")
        verifier(chemin.is_file() and chemin.stat().st_size > 0, "fichier FBX absent ou vide")
        verifier(r["octets"] == chemin.stat().st_size, "taille du rapport incohérente")
        verifier(set(r["triangles"]) == {"Caisse", "Baril"}, f"triangles : {r['triangles']}")
        verifier(chemin.read_bytes()[:18] == b"Kaydara FBX Binary", "en-tête FBX binaire absent")
        bpy.context.view_layer.update()
        verifier(matrices_proches(caisse.matrix_world, positions[0]) and matrices_proches(baril.matrix_world, positions[1]),
                 "recentrage temporaire non annulé")
        verifier(not [c for c in bpy.data.collections if c.name.startswith("Kit_Export_")],
                 "collection temporaire restée")
        try:
            fbx["exporter_fbx"](["Caisse"], str(chemin), ecraser=False)
        except ValueError:
            pass
        else:
            raise AssertionError("ecraser=False n'a pas refusé un fichier existant")
        return f"{r['octets']} octets"

    test(groupe, "exporter_fbx.exporter_fbx", export_fbx)

    def export_luau(nom_objet, options):
        lua = exiger("modele", "gen:" + nom_objet.lower())[0]["exporter_luau"]
        obj = bpy.data.objects[nom_objet]
        chemin = lua["chemin_module"](str(dossier), "JeuTest", nom_objet)
        attendu = dossier / "jeux" / "JeuTest" / "ReplicatedStorage" / "Modeles3D" / f"{nom_objet}.luau"
        verifier(Path(chemin) == attendu, f"chemin_module : {chemin}")
        r = lua["exporter_luau"](nom_objet, chemin, **options)
        json_ok(r, "rapport exporter_luau")
        texte = Path(chemin).read_text(encoding="utf-8")
        verifier(len(texte) > 0 and r["octets"] == len(texte.encode("utf-8")), "module vide ou taille incohérente")
        champs = valider_module_luau(texte, nom_objet)
        verifier(champs["nbTriangles"] == triangles(obj), "nbTriangles != triangles du mesh")
        bpy.context.view_layer.update()
        d = obj.dimensions  # Blender (x, y, z) -> Roblox (x, z, y) en taille
        attendue = (d.x, d.z, d.y)
        verifier(all(proche(a, b, 1e-3) for a, b in zip(champs["taille"], attendue)),
                 f"taille {champs['taille']} != dimensions {tuple(round(v, 4) for v in attendue)}")
        return f"{r['octets']} octets, champs {', '.join(r['champs'])}"

    test(groupe, "exporter_luau.exporter_luau (Caisse, couleurs auto)", lambda: export_luau("Caisse", {}))
    test(groupe, "exporter_luau.exporter_luau (Rocher, normales + uvs)",
         lambda: export_luau("Rocher", {"normales": True, "uvs": True, "couleurs": "coin"}))


def champs_donnees_maillage():
    """Champs de DonneesMaillage (kit/Modele3D/Types.luau) : {nom: obligatoire}."""
    texte = TYPES_MODELE3D.read_text(encoding="utf-8")
    bloc = re.search(r"export type DonneesMaillage = \{(.*?)\n\}", texte, re.S)
    verifier(bloc is not None, "type DonneesMaillage introuvable dans Types.luau")
    champs = {}
    for nom, type_, optionnel in re.findall(r"^\s*(\w+):\s*(\w+)(\?)?,", bloc.group(1), re.M):
        champs[nom] = not optionnel
    verifier({"version", "positions", "indices"} <= set(champs), f"champs lus dans Types.luau : {champs}")
    return champs


def valider_module_luau(texte, nom):
    """Reproduit MeshDepuisDonnees.Valider + les tailles contrôlées par decoder() (kit/Modele3D)."""
    lignes = texte.splitlines()
    verifier(lignes[0] == "--!strict", "première ligne --!strict absente")
    verifier("return {" in lignes and lignes[-1] == "}", "structure « return { ... } » absente")
    valeurs = dict(re.findall(r"^\t(\w+) = (.+),$", texte, re.M))
    champs = champs_donnees_maillage()
    inconnus = set(valeurs) - set(champs)
    verifier(not inconnus, f"champs hors DonneesMaillage : {sorted(inconnus)}")
    manquants = [c for c, obligatoire in champs.items() if obligatoire and c not in valeurs]
    verifier(not manquants, f"champs obligatoires absents : {manquants}")

    source = MESH_DEPUIS_DONNEES.read_text(encoding="utf-8")
    version = re.search(r"MeshDepuisDonnees\.VERSION = (\d+)", source)
    verifier(version and valeurs["version"] == version.group(1),
             f"version {valeurs['version']} != MeshDepuisDonnees.VERSION")

    def chaine(cle):
        v = valeurs[cle]
        verifier(v.startswith('"') and v.endswith('"'), f"{cle} doit être une chaîne")
        return v[1:-1]

    def vecteur(cle):
        m = re.fullmatch(r"Vector3\.new\(([-\d.e]+), ([-\d.e]+), ([-\d.e]+)\)", valeurs[cle])
        verifier(m is not None, f"{cle} doit être un Vector3.new(x, y, z) : {valeurs[cle]}")
        return tuple(float(x) for x in m.groups())

    def octets(cle, attendus):
        brut = base64.b64decode(chaine(cle), validate=True)
        verifier(len(brut) == attendus, f"{cle} : {len(brut)} octets au lieu de {attendus}")
        return brut

    verifier(chaine("nom") == nom, f"nom {chaine('nom')} != {nom} (nom du ModuleScript)")
    n_s, n_t = int(valeurs["nbSommets"]), int(valeurs["nbTriangles"])
    verifier(3 <= n_s <= 60000 and 1 <= n_t <= 20000, f"nbSommets={n_s}, nbTriangles={n_t} hors limites")
    taille, pivot = vecteur("taille"), vecteur("pivot")
    positions = struct.unpack(f"<{n_s * 3}f", octets("positions", n_s * 12))
    verifier(all(math.isfinite(x) and abs(x) < 1e6 for x in positions), "position non finie")
    for axe in range(3):
        coords = positions[axe::3]
        verifier(proche(max(coords) - min(coords), taille[axe], 1e-3), f"positions incohérentes avec taille (axe {axe})")
        verifier(proche(max(coords) + min(coords), 0.0, 1e-3), f"positions non centrées (axe {axe})")
    indices = struct.unpack(f"<{n_t * 3}H", octets("indices", n_t * 6))
    for t in range(n_t):
        a, b, c = indices[t * 3:t * 3 + 3]
        verifier(max(a, b, c) < n_s and len({a, b, c}) == 3, f"triangle {t + 1} invalide : {a}, {b}, {c}")
    verifier(len(set(indices)) == n_s, "sommets non référencés")
    if "couleurs" in valeurs:
        mode = chaine("modeCouleurs")
        verifier(mode in ("face", "coin"), f"modeCouleurs {mode}")
        octets("couleurs", (n_t * 9) if mode == "coin" else (n_t * 3))
    if "ombrage" in valeurs:
        verifier(chaine("ombrage") in ("plat", "lisse"), "ombrage doit valoir plat ou lisse")
    if "normales" in valeurs:
        octets("normales", n_t * 9)
    if "uvs" in valeurs:
        octets("uvs", n_t * 24)
    return {"nbSommets": n_s, "nbTriangles": n_t, "taille": taille, "pivot": pivot}


# --- Animation ---------------------------------------------------------------------------------------------------


def vers_blender(v):
    """Roblox (x, y, z) -> Blender (-x, z, y), convention de rig_depuis_studio.py."""
    return Vector((-v[0], v[2], v[1]))


def ecart_cframe(a, b):
    """Écarts max (position, rotation) entre deux CFrame en 12 composantes."""
    return max(abs(a[i] - b[i]) for i in range(3)), max(abs(a[i] - b[i]) for i in range(3, 12))


def tests_animation():
    groupe = "animation"
    mods = {}
    description = json.loads((FIXTURES / "r15_description.json").read_text(encoding="utf-8"))
    definition = json.loads((FIXTURES / "salut_definition.json").read_text(encoding="utf-8"))
    dossier = Path(tempfile.mkdtemp(prefix="kit_anim_"))

    def chargement():
        for nom in ("rig_depuis_studio", "rig_r15_info", "poser_cles", "exporter_animation_fbx"):
            mods[nom] = charger(f"animation/{nom}.py")
        CONTEXTE["animation"] = mods
        scene_vierge()
        return ", ".join(sorted(mods))

    test(groupe, "chargement des scripts (runpy) + scène vierge", chargement)

    def rig():
        construire = exiger("animation")[0]["rig_depuis_studio"]["construire_rig"]
        r = construire(description, "RigR15")
        json_ok(r, "rapport construire_rig")
        obj = bpy.data.objects.get("RigR15")
        verifier(obj is not None and obj.type == "ARMATURE", "armature RigR15 absente")
        os_attendus = {description["Racine"]} | set(description["Joints"])
        verifier(set(r["os"]) == os_attendus and len(obj.data.bones) == 16, f"os : {r['os']}")
        verifier(len(r["temoins"]) == 15, f"{len(r['temoins'])} témoins (attendu 15)")
        for enfant, joint in description["Joints"].items():
            bone = obj.data.bones[enfant]
            attendu = vers_blender(joint["Repere"][:3])
            verifier((bone.head_local - attendu).length < 1e-4, f"{enfant} : tête {tuple(bone.head_local)} != {tuple(attendu)}")
            verifier(bone.parent is not None and bone.parent.name == joint["Parent"], f"{enfant} : parent")
            verifier(bone.get("roblox_repere") is not None, f"{enfant} : propriété roblox_repere absente")
        for nom_temoin in r["temoins"]:
            temoin = bpy.data.objects[nom_temoin]
            partie = description["Parties"][nom_temoin[len("Temoin_"):]]
            bpy.context.view_layer.update()
            centre = sum((temoin.matrix_world @ v.co for v in temoin.data.vertices), Vector()) / 8
            verifier((centre - vers_blender(partie["CFrame"][:3])).length < 1e-3, f"{nom_temoin} mal placé")
        scene = bpy.context.scene
        verifier(scene.unit_settings.system == "NONE" and scene.render.fps == 30, "scène non réglée (NONE, 30 i/s)")
        try:
            construire(description, "RigR15")
        except ValueError:
            pass
        else:
            raise AssertionError("remplacer=False n'a pas refusé un rig existant")
        r2 = construire(description, "RigR15", remplacer=True)
        # remplacer=True supprime l'ancien objet (bpy.data.objects.remove) : `obj` est périmé, on relit par le nom.
        obj = bpy.data.objects.get("RigR15")
        verifier(obj is not None and obj.type == "ARMATURE", "armature RigR15 absente après reconstruction")
        verifier(len(obj.data.bones) == 16 and len(r2["temoins"]) == 15, "reconstruction")
        verifier(len([o for o in bpy.data.objects if o.name.startswith("Temoin_")]) == 15, "témoins en double")
        CONTEXTE["rig"] = True
        return f"{len(obj.data.bones)} os, {len(r2['temoins'])} témoins"

    test(groupe, "rig_depuis_studio.construire_rig (fixture R15)", rig)

    def info():
        inspecter = exiger("animation", "rig")[0]["rig_r15_info"]["inspecter_rig"]
        r = inspecter("RigR15")
        json_ok(r, "rapport inspecter_rig")
        verifier(r["r15"]["manquantes"] == [], f"parties manquantes : {r['r15']['manquantes']}")
        verifier(r["r15"]["parents_incoherents"] == [], f"parents incohérents : {r['r15']['parents_incoherents']}")
        verifier(r["orientation"]["detectee"] and r["orientation"]["face"] == "-Y", f"orientation : {r['orientation']}")
        verifier(r["hauteur_pied_tete"] is not None and 4.0 <= r["hauteur_pied_tete"] <= 6.0,
                 f"hauteur pied-tête {r['hauteur_pied_tete']} (attendu 4 à 6 studs)")
        verifier(r["unites"]["systeme"] == "NONE" and r["scene"]["fps"] == 30, "unités/fps")
        verifier(r["avertissements"] == [], f"avertissements : {r['avertissements']}")
        verifier(inspecter(None)["armature"] == "RigR15", "inspecter_rig(None) : armature active non trouvée")
        return f"face {r['orientation']['face']}, {r['hauteur_pied_tete']} studs"

    test(groupe, "rig_r15_info.inspecter_rig", info)

    def poser():
        poser_definition = exiger("animation", "rig")[0]["poser_cles"]["poser_definition"]
        r = poser_definition("RigR15", definition)
        json_ok(r, "rapport poser_definition")
        attendues = sorted({p for image in definition["Images"] for p in image["Poses"]})
        verifier(r["action"] == definition["Nom"], f"action {r['action']}")
        verifier(r["images"] == [0, 12, 24, 36] and r["fin"] == 36, f"images {r['images']}, fin {r['fin']}")
        verifier(sorted(r["parties"]) == attendues, f"parties {r['parties']}")
        verifier(r["cles"] == len(attendues) * len(definition["Images"]), f"{r['cles']} clés")
        verifier(r["avertissements"] == [], f"avertissements : {r['avertissements']}")
        obj = bpy.data.objects["RigR15"]
        verifier(obj.animation_data and obj.animation_data.action and obj.animation_data.action.name == r["action"],
                 "action non assignée")
        marqueurs = [(m.name, m.frame) for m in obj.animation_data.action.pose_markers]
        verifier(marqueurs == [("Salut=BrasLeve", 12)], f"marqueurs {marqueurs}")
        CONTEXTE["pose"] = r
        return f"{r['cles']} clés sur {len(r['parties'])} parties"

    test(groupe, "poser_cles.poser_definition (fixture Salut)", poser)

    def aller_retour():
        extraire = exiger("animation", "pose")[0]["poser_cles"]["extraire_definition"]
        r = extraire("RigR15")
        json_ok(r, "définition extraite")
        verifier(r["Nom"] == definition["Nom"] and r["Priorite"] == "Action" and r["Boucle"] is False,
                 f"en-tête {r['Nom']}, {r['Priorite']}, {r['Boucle']}")
        verifier(len(r["Images"]) == len(definition["Images"]), f"{len(r['Images'])} images extraites")
        identite = [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1]
        pire_pos = pire_rot = 0.0
        for source, extraite in zip(definition["Images"], r["Images"]):
            verifier(proche(extraite["Temps"], source["Temps"], 1 / 60), f"Temps {extraite['Temps']} != {source['Temps']}")
            verifier(extraite["Style"] == source["Style"] and extraite["Direction"] == source["Direction"],
                     f"style {extraite['Style']}/{extraite['Direction']} à {source['Temps']} s")
            for partie, valeur in extraite["Poses"].items():
                attendu = source["Poses"].get(partie, identite)
                e_pos, e_rot = ecart_cframe(valeur, attendu)
                pire_pos, pire_rot = max(pire_pos, e_pos), max(pire_rot, e_rot)
                verifier(e_pos <= TOL_STUD and e_rot <= TOL_ROT,
                         f"{partie} à {source['Temps']} s : écart position {e_pos:.5f}, rotation {e_rot:.5f}")
        marqueurs = [(m["Nom"], m.get("Valeur"), m["Temps"]) for m in r["Marqueurs"]]
        verifier(marqueurs == [("Salut", "BrasLeve", 0.4)], f"marqueurs {marqueurs}")
        verifier(r["Avertissements"] == [], f"avertissements : {r['Avertissements']}")
        return f"écart max position {pire_pos:.2e} stud, rotation {pire_rot:.2e}"

    test(groupe, "poser_cles.extraire_definition (aller-retour)", aller_retour)

    def verification():
        verifier_animation = exiger("animation", "pose")[0]["exporter_animation_fbx"]["verifier_animation"]
        r = verifier_animation("RigR15", definition["Nom"])
        json_ok(r, "rapport verifier_animation")
        verifier(r["bloquants"] == [], f"bloquants : {r['bloquants']}")
        verifier([round(x) for x in r["plage"]] == [0, 36], f"plage {r['plage']}")
        verifier(proche(r["duree_s"], 1.2, 1e-3), f"durée {r['duree_s']}")
        verifier(r["avertissements"] == [], f"avertissements : {r['avertissements']}")
        return f"{r['duree_s']} s"

    test(groupe, "exporter_animation_fbx.verifier_animation", verification)

    def export():
        exporter = exiger("animation", "pose")[0]["exporter_animation_fbx"]["exporter_animation"]
        chemin = dossier / "assets" / "SalutTest.fbx"
        r = exporter(str(chemin), "RigR15", definition["Nom"])
        json_ok(r, "rapport exporter_animation")
        verifier(chemin.is_file() and chemin.stat().st_size > 0, "fichier FBX absent ou vide")
        verifier(r["taille_octets"] == chemin.stat().st_size, "taille du rapport incohérente")
        verifier(chemin.read_bytes()[:18] == b"Kaydara FBX Binary", "en-tête FBX binaire absent")
        verifier(r["images"] == [0, 36] and r["objets"] == ["RigR15"], f"rapport : {r['images']}, {r['objets']}")
        return f"{r['taille_octets']} octets"

    test(groupe, "exporter_animation_fbx.exporter_animation", export)


# --- Rapport -----------------------------------------------------------------------------------------------------


def tableau():
    largeurs = [max(len(str(ligne[i])) for ligne in RESULTATS + [("Groupe", "Test", "Résultat")]) for i in range(3)]
    largeurs[1] = min(largeurs[1], 58)
    print("\n" + "=" * 100)
    print("RÉCAPITULATIF")
    print(f"{'Groupe':<{largeurs[0]}}  {'Test':<{largeurs[1]}}  {'Résultat':<{largeurs[2]}}  Détail")
    for groupe, nom, statut, detail in RESULTATS:
        detail = detail if len(detail) <= 90 else detail[:87] + "..."
        print(f"{groupe:<{largeurs[0]}}  {nom[:largeurs[1]]:<{largeurs[1]}}  {statut:<{largeurs[2]}}  {detail}")
    ok = sum(1 for r in RESULTATS if r[2] == "OK")
    print("=" * 100)
    print(f"{ok}/{len(RESULTATS)} tests réussis, {sum(1 for r in RESULTATS if r[2] == 'ÉCHEC')} échec(s), "
          f"{sum(1 for r in RESULTATS if r[2] == 'SAUTÉ')} sauté(s).")
    return ok == len(RESULTATS)


def main():
    print(f"Tests Blender du kit - Blender {bpy.app.version_string}, Python {sys.version.split()[0]}")
    print(f"Racine du panel : {RACINE}")
    tests_modele()
    tests_animation()
    reussi = tableau()
    sys.stdout.flush()
    sys.stderr.flush()
    # os._exit : évite un éventuel blocage à la fermeture de bpy ; le code de sortie fait foi pour la CI.
    os._exit(0 if reussi else 1)


if __name__ == "__main__":
    main()
