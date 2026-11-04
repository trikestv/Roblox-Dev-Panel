# tools/

Outils tiers externes au code des jeux, installés ici par le skill `/installer-anim-vfx`, chacun à une version ou un commit épinglé. Leur contenu n'est pas versionné (voir `.gitignore`) : seul ce fichier l'est.

| Dossier | Outil | Épinglage |
|---|---|---|
| `animation-mcp/` | Serveur MCP d'animations de combat R15 (ThatGuyTHD/animation-mcp), Blender en sous-processus | commit `f6b99194df1155590c9f34d134e0073db4553935`, `mcp<2` (résolu : mcp 1.30.0, pillow 13.0.0, `uv.lock` local) ; MCP en `--scope local` |
| `keyframe-uploader/` | `rpx` : publication de KeyframeSequence via Open Cloud (venv) ; sources dans `src/` | `keyframe-uploader==0.1.0` avec hash ; `src` au commit `05f16f23c8f0f349ade057a0d5afa8718d856da8` |
| `animate-roblox-characters/` | Clone source du skill du même nom (copié dans `.claude/skills/`) | tag `v1.0.0` (`760ec0bf…`) |
| `anim-gif/` | venv Pillow pour les aperçus GIF du skill | `Pillow==12.3.0` |

Revue de sécurité de chaque outil : `docs/recherche/revue-outils-anim-vfx.json`.
