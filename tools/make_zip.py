"""Construit le zip d'un mod pour HOOD Mod Loader (Imaakaw) depuis le même dossier que le .pck.
Usage : python make_zip.py <dossier_source> <sortie.zip>
Chaque fichier <src>/a/b.ext devient a/b.ext dans le zip (= res://a/b.ext une fois monté) ;
le loader reconnaît le mod à mods/<id>/mod.json."""
import os, sys, zipfile, json

def build(src, out):
    files = []
    for root, _, names in os.walk(src):
        if "__pycache__" in root:
            continue
        for n in sorted(names):
            full = os.path.join(root, n)
            files.append((os.path.relpath(full, src).replace(os.sep, '/'), full))
    files.sort()
    empty = [rel for rel, full in files if os.path.getsize(full) == 0]
    if empty:
        sys.exit('ERREUR : fichier(s) vide(s) : ' + ', '.join(empty))
    manifests = [rel for rel, _ in files if rel.count('/') == 2 and rel.startswith('mods/') and rel.endswith('/mod.json')]
    if len(manifests) != 1:
        sys.exit('ERREUR : il faut exactement un mods/<id>/mod.json, trouvé : %s' % manifests)
    json.load(open(os.path.join(src, manifests[0]), encoding='utf-8'))
    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
        for rel, full in files:
            z.write(full, rel)
    print('%s : %d fichiers, %d octets (%s)' % (out, len(files), os.path.getsize(out), manifests[0]))

if __name__ == '__main__':
    build(sys.argv[1], sys.argv[2])
