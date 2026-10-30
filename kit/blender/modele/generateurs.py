# generateurs.py : briques low-poly procédurales (bmesh) dimensionnées en studs, colorées par vertex colors.
# caisse, baril, rocher, arbre (feuillu ou sapin), cloture, pilier, mur (avec porte ou fenêtre), galerie.
#
# Exécution par Claude (MCP Blender, outil execute_blender_code) :
#   import runpy, json
#   m = runpy.run_path(r"<RACINE_PANEL>/kit/blender/modele/generateurs.py")
#   print(json.dumps(m["caisse"]("Caisse_01", largeur=4, hauteur=4, profondeur=4, remplacer=True), ensure_ascii=False))
# Repli si runpy est refusé : coller tout ce fichier puis l'appel dans le même code.
#
# Prérequis : Blender 5.2, Unit System = None (nettoyer.configurer_scene) : 1 unité Blender = 1 stud.
# Chaque objet : un seul mesh, un seul matériau (M_Kit_Sommets : Color Attribute -> Base Color), une couche UV
# (projection planaire, 0..1), un attribut couleur 'Col' (BYTE_COLOR, coin de face, sRGB), origine en bas au centre,
# avant tourné vers -Y (vue Front de Blender). Les n-gons sont triangulés ; les normales sont recalculées.
# Couleurs : (r, g, b) en entiers 0..255, (r, g, b) en flottants 0..1, ou "#RRGGBB".
# Pour voir les couleurs dans le viewport : Solid > Color > Attribute, ou Material Preview.

import math
import random
import re

import bmesh
import bpy
from mathutils import Matrix, Vector

MATERIAU_SOMMETS = "M_Kit_Sommets"
ATTRIBUT_COULEUR = "Col"
COLLECTION_DEFAUT = "Kit_Modeles"
EPS = 1e-6

BOIS = (150, 104, 62)
BOIS_FONCE = (98, 66, 40)
METAL = (90, 92, 98)
PIERRE = (128, 126, 120)
FEUILLAGE = (78, 140, 62)
SAPIN = (44, 104, 64)
ENDUIT = (214, 204, 186)
ENCADREMENT = (120, 96, 72)


# --- Couleurs et matériau ----------------------------------------------------------------------------------------


def couleur(c):
    """Normalise une couleur en (r, g, b, a) flottants sRGB 0..1."""
    if isinstance(c, str):
        h = c.lstrip("#")
        if len(h) != 6:
            raise ValueError("Couleur hexadécimale attendue : #RRGGBB")
        return (int(h[0:2], 16) / 255, int(h[2:4], 16) / 255, int(h[4:6], 16) / 255, 1.0)
    r, g, b = c[0], c[1], c[2]
    if all(isinstance(v, int) for v in (r, g, b)):
        return (r / 255, g / 255, b / 255, 1.0)
    return (float(r), float(g), float(b), 1.0)


def _nuance(c, facteur):
    return (min(1.0, c[0] * facteur), min(1.0, c[1] * facteur), min(1.0, c[2] * facteur), 1.0)


def materiau_couleurs_sommets(nom=MATERIAU_SOMMETS):
    """Matériau partagé : Color Attribute 'Col' branché sur Base Color du Principled BSDF (art/blender.md,
    Vertex painting). Créé une fois ; materials.new crée déjà Principled + Output (Blender 5.x)."""
    mat = bpy.data.materials.get(nom)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(nom)
    arbre = mat.node_tree
    principled = next((n for n in arbre.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if principled is None:
        principled = arbre.nodes.new("ShaderNodeBsdfPrincipled")
        sortie = next((n for n in arbre.nodes if n.type == "OUTPUT_MATERIAL"), None)
        if sortie is None:
            sortie = arbre.nodes.new("ShaderNodeOutputMaterial")
        arbre.links.new(principled.outputs["BSDF"], sortie.inputs["Surface"])
    noeud = arbre.nodes.new("ShaderNodeVertexColor")
    noeud.layer_name = ATTRIBUT_COULEUR
    noeud.location = (principled.location.x - 300, principled.location.y)
    arbre.links.new(noeud.outputs["Color"], principled.inputs["Base Color"])
    principled.inputs["Roughness"].default_value = 0.8
    principled.inputs["Metallic"].default_value = 0.0
    return mat


def _collection(nom):
    col = bpy.data.collections.get(nom)
    if col is None:
        col = bpy.data.collections.new(nom)
    scene_col = bpy.context.scene.collection
    if col.name not in scene_col.children.keys():
        scene_col.children.link(col)
    return col


# --- Construction ------------------------------------------------------------------------------------------------


class _Constructeur:
    """Accumule sommets et faces dans un BMesh, avec une couleur par face."""

    def __init__(self):
        self.bm = bmesh.new()
        self.couleurs = {}

    def sommet(self, x, y, z):
        return self.bm.verts.new((x, y, z))

    def face(self, sommets, c):
        f = self.bm.faces.new(sommets)
        self.couleurs[f] = c
        return f

    def boite(self, cx, cy, z0, sx, sy, sz, c):
        """Pavé fermé : centre (cx, cy) en X/Y, de z0 à z0 + sz."""
        x0, x1 = cx - sx / 2, cx + sx / 2
        y0, y1 = cy - sy / 2, cy + sy / 2
        z1 = z0 + sz
        v = [self.sommet(x, y, z) for z in (z0, z1) for y in (y0, y1) for x in (x0, x1)]
        # v[zi*4 + yi*2 + xi] ; faces dans l'ordre anti-horaire vu de l'extérieur.
        for idx in ((0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)):
            self.face([v[i] for i in idx], c)

    def revolution(self, profil, segments, couleurs_bandes, cx=0.0, cy=0.0, angle0=0.0, couleur_bas=None, couleur_haut=None):
        """Solide de révolution autour de Z. profil : [(rayon, z), ...] z croissant ; rayon 0 = pointe.
        couleurs_bandes[i] : couleur entre l'anneau i et i+1 (len(profil) - 1 entrées)."""
        if len(profil) < 2 or len(couleurs_bandes) != len(profil) - 1:
            raise ValueError("profil >= 2 points et une couleur par bande")
        angles = [angle0 + 2 * math.pi * k / segments for k in range(segments)]
        anneaux = []
        for r, z in profil:
            if r <= EPS:
                anneaux.append([self.sommet(cx, cy, z)])
            else:
                anneaux.append([self.sommet(cx + r * math.cos(a), cy + r * math.sin(a), z) for a in angles])
        for i in range(len(anneaux) - 1):
            bas, haut, c = anneaux[i], anneaux[i + 1], couleurs_bandes[i]
            for k in range(segments):
                k2 = (k + 1) % segments
                if len(bas) == 1 and len(haut) == 1:
                    continue
                if len(bas) == 1:
                    self.face([bas[0], haut[k2], haut[k]], c)
                elif len(haut) == 1:
                    self.face([bas[k], bas[k2], haut[0]], c)
                else:
                    self.face([bas[k], bas[k2], haut[k2], haut[k]], c)
        if len(anneaux[0]) > 1:
            self.face(list(reversed(anneaux[0])), couleur_bas or couleurs_bandes[0])
        if len(anneaux[-1]) > 1:
            self.face(anneaux[-1], couleur_haut or couleurs_bandes[-1])

    def icosphere(self, subdivisions, rayon=1.0):
        res = bmesh.ops.create_icosphere(self.bm, subdivisions=subdivisions, radius=rayon, matrix=Matrix.Identity(4), calc_uvs=False)
        sommets = res["verts"]
        faces = {f for v in sommets for f in v.link_faces}
        return sommets, faces


def _uv_planaires(bm, couche_uv, etendue):
    """Projection planaire par face selon l'axe dominant de la normale, ramenée dans 0..1."""
    bm.normal_update()
    minis = [min(v.co[i] for v in bm.verts) for i in range(3)]
    for f in bm.faces:
        n = f.normal
        axe = max(range(3), key=lambda i: abs(n[i]))
        a, b = [(1, 2), (0, 2), (0, 1)][axe]
        for boucle in f.loops:
            co = boucle.vert.co
            u = ((co[a] - minis[a]) / etendue) % 1.0 if etendue > EPS else 0.0
            w = ((co[b] - minis[b]) / etendue) % 1.0 if etendue > EPS else 0.0
            boucle[couche_uv].uv = (u, w)


def _nom_sur(nom):
    """Nom ASCII (lettres, chiffres, _) : le Reimport Studio apparie les meshes par nom."""
    propre = re.sub(r"_+", "_", re.sub(r"[^A-Za-z0-9_]+", "_", str(nom))).strip("_")
    if not propre or propre[0].isdigit():
        propre = "Objet_" + propre
    return propre[:60]


def _supprimer_existant(nom, remplacer):
    obj = bpy.data.objects.get(nom)
    if obj is None:
        return
    if not remplacer:
        raise ValueError(f"L'objet {nom} existe déjà : passer remplacer=True ou un autre nom")
    mesh = obj.data if obj.type == "MESH" else None
    bpy.data.objects.remove(obj, do_unlink=True)
    if mesh is not None and mesh.users == 0:
        bpy.data.meshes.remove(mesh)


def _finaliser(cons, nom, position, collection, remplacer, parametres):
    bm = cons.bm
    try:
        couche_couleur = bm.loops.layers.color.new(ATTRIBUT_COULEUR)
        for f, c in cons.couleurs.items():
            if f.is_valid:
                for boucle in f.loops:
                    boucle[couche_couleur] = c
        xs = [v.co.x for v in bm.verts]
        ys = [v.co.y for v in bm.verts]
        zs = [v.co.z for v in bm.verts]
        dims = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
        couche_uv = bm.loops.layers.uv.new("UVMap")
        _uv_planaires(bm, couche_uv, max(dims))
        # Couleurs et UV sont posées avant : la triangulation recopie les données de coin.
        ngons = [f for f in bm.faces if len(f.verts) > 4]
        if ngons:
            bmesh.ops.triangulate(bm, faces=ngons, quad_method="BEAUTY", ngon_method="BEAUTY")
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        nom_final = _nom_sur(nom)
        _supprimer_existant(nom_final, remplacer)
        mesh = bpy.data.meshes.new(nom_final)
        bm.to_mesh(mesh)
    finally:
        bm.free()
    mesh.update()
    if ATTRIBUT_COULEUR in mesh.color_attributes:
        mesh.color_attributes.active_color_name = ATTRIBUT_COULEUR
        mesh.color_attributes.default_color_name = ATTRIBUT_COULEUR
    mesh.materials.append(materiau_couleurs_sommets())
    obj = bpy.data.objects.new(nom_final, mesh)
    _collection(collection).objects.link(obj)
    obj.location = Vector(position)
    mesh.calc_loop_triangles()
    return {
        "nom": obj.name,
        "triangles": len(mesh.loop_triangles),
        "sommets": len(mesh.vertices),
        "dimensions_studs": {"x": round(dims[0], 3), "y_hauteur": round(dims[2], 3), "z": round(dims[1], 3)},
        "position_blender": list(obj.location),
        "parametres": parametres,
    }


def _verifier_positif(**valeurs):
    for cle, v in valeurs.items():
        if not (isinstance(v, (int, float)) and v > 0):
            raise ValueError(f"{cle} doit être > 0 (reçu {v!r})")


# --- Générateurs -------------------------------------------------------------------------------------------------


def caisse(nom="Caisse", largeur=4.0, hauteur=4.0, profondeur=4.0, cadre=0.35, retrait=0.12,
           couleur_bois=BOIS, couleur_cadre=BOIS_FONCE, position=(0, 0, 0), collection=COLLECTION_DEFAUT, remplacer=False):
    """Caisse en bois : panneaux en retrait + 12 montants. ~156 triangles."""
    _verifier_positif(largeur=largeur, hauteur=hauteur, profondeur=profondeur, cadre=cadre)
    if 2 * cadre >= min(largeur, hauteur, profondeur):
        raise ValueError("cadre trop épais pour la taille de la caisse")
    cb, cc = couleur(couleur_bois), couleur(couleur_cadre)
    k = _Constructeur()
    L, H, P, c = largeur, hauteur, profondeur, cadre
    r = min(retrait, c * 0.9)
    k.boite(0, 0, r, L - 2 * r, P - 2 * r, H - 2 * r, cb)
    for y in (-(P - c) / 2, (P - c) / 2):
        for z in (0, H - c):
            k.boite(0, y, z, L, c, c, cc)  # le long de X, pleine longueur
    for x in (-(L - c) / 2, (L - c) / 2):
        for z in (0, H - c):
            k.boite(x, 0, z, c, P - 2 * c, c, cc)  # le long de Y, entre les précédents
        for y in (-(P - c) / 2, (P - c) / 2):
            k.boite(x, y, c, c, c, H - 2 * c, cc)  # montants verticaux
    return _finaliser(k, nom, position, collection, remplacer, {"largeur": L, "hauteur": H, "profondeur": P})


def baril(nom="Baril", rayon=1.5, hauteur=4.0, segments=12, renflement=0.12, couleur_bois=BOIS,
          couleur_cerclage=METAL, position=(0, 0, 0), collection=COLLECTION_DEFAUT, remplacer=False):
    """Tonneau renflé avec 3 cerclages. ~segments x 22 triangles."""
    _verifier_positif(rayon=rayon, hauteur=hauteur)
    if not 3 <= segments <= 64:
        raise ValueError("segments entre 3 et 64")
    cb, cm = couleur(couleur_bois), couleur(couleur_cerclage)
    niveaux = [0.0, 0.08, 0.13, 0.47, 0.53, 0.87, 0.92, 1.0]
    profil = [(rayon * (1 + renflement * math.sin(math.pi * t)), hauteur * t) for t in niveaux]
    bandes = [cb, cm, cb, cm, cb, cm, cb]
    k = _Constructeur()
    k.revolution(profil, segments, bandes, couleur_bas=_nuance(cb, 0.8), couleur_haut=_nuance(cb, 0.8))
    return _finaliser(k, nom, position, collection, remplacer, {"rayon": rayon, "hauteur": hauteur, "segments": segments})


def rocher(nom="Rocher", taille=4.0, hauteur=None, subdivisions=2, irregularite=0.35, graine=1,
           couleur_pierre=PIERRE, position=(0, 0, 0), collection=COLLECTION_DEFAUT, remplacer=False):
    """Icosphère déformée par des bosses aléatoires (graine reproductible), base aplatie.
    taille : plus grande dimension horizontale ; hauteur : par défaut 0,6 x taille. subdivisions 1 = 80 triangles,
    2 = 320, 3 = 1 280."""
    _verifier_positif(taille=taille)
    if not 1 <= subdivisions <= 4:
        raise ValueError("subdivisions entre 1 et 4")
    hauteur = hauteur if hauteur is not None else taille * 0.6
    _verifier_positif(hauteur=hauteur)
    alea = random.Random(graine)
    k = _Constructeur()
    sommets, faces = k.icosphere(subdivisions)
    bosses = []
    for _ in range(7):
        d = Vector((alea.uniform(-1, 1), alea.uniform(-1, 1), alea.uniform(-0.6, 1))).normalized()
        bosses.append((d, alea.uniform(-1, 1) * irregularite))
    for v in sommets:
        n = v.co.normalized()
        rayon = 1.0 + sum(a * max(0.0, n.dot(d)) ** 2 for d, a in bosses) + alea.uniform(-0.06, 0.06) * irregularite
        v.co = n * max(0.3, rayon)
    zs = [v.co.z for v in sommets]
    coupe = min(zs) + 0.2 * (max(zs) - min(zs))
    for v in sommets:
        if v.co.z < coupe:
            v.co.z = coupe
    xs = [v.co.x for v in sommets]
    ys = [v.co.y for v in sommets]
    zs = [v.co.z for v in sommets]
    cx, cy = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2
    eh = max(max(xs) - min(xs), max(ys) - min(ys))
    ev = max(zs) - min(zs)
    for v in sommets:
        v.co = Vector(((v.co.x - cx) * taille / eh, (v.co.y - cy) * taille / eh, (v.co.z - min(zs)) * hauteur / ev))
    cp = couleur(couleur_pierre)
    for f in faces:
        k.couleurs[f] = _nuance(cp, alea.uniform(0.86, 1.08))
    # Les faces de la base aplatie forment un plan : on garde leurs triangles (le mesh reste étanche).
    return _finaliser(k, nom, position, collection, remplacer, {"taille": taille, "hauteur": hauteur, "graine": graine})


def arbre(nom="Arbre", hauteur=10.0, style="feuillu", rayon_tronc=0.45, segments=7, touffes=1, graine=1,
          couleur_tronc=BOIS_FONCE, couleur_feuillage=None, position=(0, 0, 0), collection=COLLECTION_DEFAUT, remplacer=False):
    """Arbre low-poly : tronc conique + feuillage. style 'feuillu' (1 à 3 touffes d'icosphères) ou 'sapin'
    (3 cônes empilés). ~150 à 500 triangles."""
    _verifier_positif(hauteur=hauteur, rayon_tronc=rayon_tronc)
    if style not in ("feuillu", "sapin"):
        raise ValueError("style : 'feuillu' ou 'sapin'")
    alea = random.Random(graine)
    ct = couleur(couleur_tronc)
    cf = couleur(couleur_feuillage if couleur_feuillage is not None else (FEUILLAGE if style == "feuillu" else SAPIN))
    k = _Constructeur()
    if style == "feuillu":
        haut_tronc = hauteur * 0.45
        rayon_houppier = hauteur * 0.3
        k.revolution([(rayon_tronc, 0.0), (rayon_tronc * 0.7, haut_tronc + rayon_houppier * 0.3)], segments, [ct])
        centres = [(0.0, 0.0, hauteur - rayon_houppier, rayon_houppier)]
        for i in range(max(0, min(touffes, 3) - 1)):
            a = alea.uniform(0, 2 * math.pi)
            rr = rayon_houppier * alea.uniform(0.55, 0.7)
            centres.append((math.cos(a) * rayon_houppier * 0.7, math.sin(a) * rayon_houppier * 0.7, hauteur - rayon_houppier * 1.3, rr))
        for cx, cy, cz, r in centres:
            sommets, faces = k.icosphere(1)
            for v in sommets:
                n = v.co.normalized()
                s = r * alea.uniform(0.88, 1.1)
                v.co = Vector((cx + n.x * s, cy + n.y * s, cz + n.z * s * 0.85))
            for f in faces:
                k.couleurs[f] = _nuance(cf, alea.uniform(0.85, 1.1))
        # Hauteur réelle à ±10 % près (touffes aléatoires) : la valeur exacte est dans le rapport (dimensions_studs).
    else:
        haut_tronc = hauteur * 0.22
        k.revolution([(rayon_tronc, 0.0), (rayon_tronc * 0.8, haut_tronc + hauteur * 0.1)], segments, [ct])
        etages = 3
        rayon_base = hauteur * 0.28
        hauteur_cone = (hauteur - haut_tronc) / etages * 1.6
        for i in range(etages):
            z0 = haut_tronc + i * (hauteur - haut_tronc - hauteur_cone) / (etages - 1)
            r = rayon_base * (1 - 0.25 * i)
            k.revolution([(r, z0), (0.0, z0 + hauteur_cone)], max(segments, 6), [_nuance(cf, 1.0 + 0.06 * i)],
                         angle0=i * 0.4, couleur_bas=_nuance(cf, 0.7))
    return _finaliser(k, nom, position, collection, remplacer, {"hauteur": hauteur, "style": style, "graine": graine})


def cloture(nom="Cloture", longueur=12.0, hauteur=3.0, espacement=4.0, nb_poteaux=None, section=0.4, traverses=2,
            pointe=True, couleur_bois=BOIS, position=(0, 0, 0), collection=COLLECTION_DEFAUT, remplacer=False):
    """Clôture le long de X : poteaux carrés (pointus si pointe) + traverses posées devant (côté -Y)."""
    _verifier_positif(longueur=longueur, hauteur=hauteur, espacement=espacement, section=section)
    n = nb_poteaux if nb_poteaux is not None else max(2, round(longueur / espacement) + 1)
    if n < 2:
        raise ValueError("au moins 2 poteaux")
    cb = couleur(couleur_bois)
    k = _Constructeur()
    rayon = section / math.sqrt(2)  # carré de côté `section` = révolution à 4 segments tournée de 45°
    for i in range(n):
        x = -longueur / 2 + section / 2 + i * (longueur - section) / (n - 1)
        profil = [(rayon, 0.0), (rayon, hauteur)]
        if pointe:
            profil.append((0.0, hauteur + section * 0.6))
        k.revolution(profil, 4, [_nuance(cb, 0.85)] * (len(profil) - 1), cx=x, angle0=math.pi / 4)
    epaisseur, haut_traverse = section * 0.45, section * 0.7
    for j in range(max(1, traverses)):
        t = (j + 1) / (max(1, traverses) + 1)
        z = hauteur * (0.2 + 0.65 * t) - haut_traverse / 2
        k.boite(0, -section / 2 - epaisseur / 2, z, longueur, epaisseur, haut_traverse, cb)
    return _finaliser(k, nom, position, collection, remplacer, {"longueur": longueur, "hauteur": hauteur, "poteaux": n})


def pilier(nom="Pilier", hauteur=8.0, rayon=0.8, segments=10, socle=True, chapiteau=True, couleur_pierre=ENDUIT,
           position=(0, 0, 0), collection=COLLECTION_DEFAUT, remplacer=False):
    """Colonne : socle et chapiteau carrés (facultatifs) + fût légèrement conique."""
    _verifier_positif(hauteur=hauteur, rayon=rayon)
    cp = couleur(couleur_pierre)
    k = _Constructeur()
    cote, epaisseur = rayon * 2.6, max(0.2, hauteur * 0.07)
    z_bas = epaisseur if socle else 0.0
    z_haut = hauteur - epaisseur if chapiteau else hauteur
    if z_haut - z_bas <= EPS:
        raise ValueError("pilier trop court pour socle + chapiteau")
    if socle:
        k.boite(0, 0, 0, cote, cote, epaisseur, _nuance(cp, 0.9))
    k.revolution([(rayon * 1.05, z_bas), (rayon * 0.95, z_haut)], segments, [cp])
    if chapiteau:
        k.boite(0, 0, z_haut, cote, cote, epaisseur, _nuance(cp, 0.9))
    return _finaliser(k, nom, position, collection, remplacer, {"hauteur": hauteur, "rayon": rayon})


def mur(nom="Mur", longueur=12.0, hauteur=8.0, epaisseur=1.0, ouverture=None, largeur_ouverture=4.0,
        hauteur_ouverture=6.0, allege=3.0, decalage=0.0, couleur_mur=ENDUIT, couleur_encadrement=ENCADREMENT,
        position=(0, 0, 0), collection=COLLECTION_DEFAUT, remplacer=False):
    """Mur le long de X (épaisseur en Y), étanche, avec ouverture=None, 'porte' (depuis le sol) ou 'fenetre'
    (bas à `allege` studs). decalage : centre de l'ouverture en X. Les tableaux de l'ouverture prennent
    couleur_encadrement. Repère : porte Roblox standard ≈ 4 x 7 studs pour un avatar de 5 studs (choix du kit)."""
    _verifier_positif(longueur=longueur, hauteur=hauteur, epaisseur=epaisseur)
    if ouverture not in (None, "porte", "fenetre"):
        raise ValueError("ouverture : None, 'porte' ou 'fenetre'")
    cm, ce = couleur(couleur_mur), couleur(couleur_encadrement)
    xs, zs = [-longueur / 2, longueur / 2], [0.0, hauteur]
    trou = None
    if ouverture:
        _verifier_positif(largeur_ouverture=largeur_ouverture, hauteur_ouverture=hauteur_ouverture)
        ox0, ox1 = decalage - largeur_ouverture / 2, decalage + largeur_ouverture / 2
        oz0 = 0.0 if ouverture == "porte" else allege
        oz1 = oz0 + hauteur_ouverture
        if ox0 <= -longueur / 2 + EPS or ox1 >= longueur / 2 - EPS or oz1 >= hauteur - EPS or oz0 < 0:
            raise ValueError("l'ouverture doit rester à l'intérieur du mur (montants et linteau non nuls)")
        xs += [ox0, ox1]
        zs += [oz0, oz1]
        trou = (ox0, ox1, oz0, oz1)
    xs = sorted({round(x, 6) for x in xs})
    zs = sorted({round(z, 6) for z in zs})

    def plein(i, j):
        if i < 0 or j < 0 or i >= len(xs) - 1 or j >= len(zs) - 1:
            return False
        if trou is None:
            return True
        ox0, ox1, oz0, oz1 = trou
        dedans = xs[i] >= ox0 - EPS and xs[i + 1] <= ox1 + EPS and zs[j] >= oz0 - EPS and zs[j + 1] <= oz1 + EPS
        return not dedans

    def dans_grille(i, j):
        return 0 <= i < len(xs) - 1 and 0 <= j < len(zs) - 1

    k = _Constructeur()
    e = epaisseur / 2
    avant = [[k.sommet(x, -e, z) for z in zs] for x in xs]
    arriere = [[k.sommet(x, e, z) for z in zs] for x in xs]
    for i in range(len(xs) - 1):
        for j in range(len(zs) - 1):
            if not plein(i, j):
                continue
            k.face([avant[i][j], avant[i + 1][j], avant[i + 1][j + 1], avant[i][j + 1]], cm)
            k.face([arriere[i][j], arriere[i][j + 1], arriere[i + 1][j + 1], arriere[i + 1][j]], cm)
            # Chant entre la cellule et un voisin vide : bord extérieur (couleur mur) ou tableau (encadrement).
            for (vi, vj), (a, b) in (
                ((i, j - 1), ((i, j), (i + 1, j))),
                ((i, j + 1), ((i + 1, j + 1), (i, j + 1))),
                ((i - 1, j), ((i, j + 1), (i, j))),
                ((i + 1, j), ((i + 1, j), (i + 1, j + 1))),
            ):
                if plein(vi, vj):
                    continue
                c = ce if dans_grille(vi, vj) else cm
                (ai, aj), (bi, bj) = a, b
                k.face([avant[ai][aj], arriere[ai][aj], arriere[bi][bj], avant[bi][bj]], c)
    # Sommets du coin de porte au sol : tous utilisés par des cellules pleines ; rien d'isolé à retirer.
    isoles = [v for v in k.bm.verts if not v.link_faces]
    if isoles:
        bmesh.ops.delete(k.bm, geom=isoles, context="VERTS")
    return _finaliser(k, nom, position, collection, remplacer,
                      {"longueur": longueur, "hauteur": hauteur, "epaisseur": epaisseur, "ouverture": ouverture})


# --- Formes sur mesure ---------------------------------------------------------------------------------------------
# k = Constructeur() ; k.boite(cx, cy, z0, sx, sy, sz, couleur(...)) ; k.revolution([(r, z), ...], segments, [c, ...])
# k.face([k.sommet(x, y, z), ...], c) ; puis creer_objet(k, "Nom") : mêmes conventions que les générateurs.
Constructeur = _Constructeur


def creer_objet(constructeur, nom, position=(0, 0, 0), collection=COLLECTION_DEFAUT, remplacer=False, parametres=None):
    """Transforme un Constructeur rempli en objet Blender (couleurs, UV, triangulation des n-gons, matériau)."""
    return _finaliser(constructeur, nom, position, collection, remplacer, parametres or {})


def galerie(espacement=10.0, remplacer=True):
    """Crée un exemplaire de chaque générateur, alignés le long de X (aperçu ou test du kit)."""
    appels = [
        lambda p: caisse("Galerie_Caisse", position=p, remplacer=remplacer),
        lambda p: baril("Galerie_Baril", position=p, remplacer=remplacer),
        lambda p: rocher("Galerie_Rocher", position=p, remplacer=remplacer),
        lambda p: arbre("Galerie_Feuillu", style="feuillu", touffes=3, position=p, remplacer=remplacer),
        lambda p: arbre("Galerie_Sapin", style="sapin", position=p, remplacer=remplacer),
        lambda p: cloture("Galerie_Cloture", longueur=8, position=p, remplacer=remplacer),
        lambda p: pilier("Galerie_Pilier", position=p, remplacer=remplacer),
        lambda p: mur("Galerie_Porte", ouverture="porte", hauteur_ouverture=7, position=p, remplacer=remplacer),
        lambda p: mur("Galerie_Fenetre", ouverture="fenetre", hauteur_ouverture=3, position=p, remplacer=remplacer),
    ]
    rapports = []
    x = 0.0
    for appel in appels:
        rapports.append(appel((x, 0.0, 0.0)))
        x += espacement + 6.0
    return {"objets": rapports, "triangles": sum(r["triangles"] for r in rapports)}
