#!/usr/bin/env python3
"""Copie dans le paquet Qt 6, son moteur web et les bibliothèques dont ils ont besoin."""
import fnmatch, os, shutil, subprocess, sys

dest, triplet = sys.argv[1], sys.argv[2]
root = sys.argv[3] if len(sys.argv) > 3 else "/"
libdirs = [os.path.join(root, d, triplet) for d in ("usr/lib", "lib")]
libdirs += [os.path.join(libdirs[0], d) for d in ("pulseaudio", "nss", "libproxy")]
qt = os.path.join(dest, "qt6")

# Toujours ceux du téléphone
SYSTEM = ["libc.so.*", "libm.so.*", "libdl.so.*", "libpthread.so.*", "librt.so.*", "libresolv.so.*",
          "ld-linux*", "libstdc++.so.*", "libgcc_s.so.*"]
# Ceux du téléphone s'il les a, sinon les nôtres
FALLBACK = ["libEGL*", "libGL*", "libOpenGL*", "libgbm*", "libdrm*", "libwayland-*", "libpulse*", "libasound*",
            "libdbus-1*", "libsystemd*", "libudev*", "libapparmor*", "libnss*", "libnspr4*", "libplc4*",
            "libplds4*", "libsmime3*", "libsoftokn3*", "libfreebl*"]

def match(name, patterns):
    return any(fnmatch.fnmatch(name, p) for p in patterns)

def real(path):
    # suit les liens absolus à l'intérieur de "root"
    while os.path.islink(path):
        target = os.readlink(path)
        path = os.path.join(root, target.lstrip("/")) if os.path.isabs(target) else os.path.join(os.path.dirname(path), target)
    return path

def copy_tree(src, dst):
    src = os.path.join(root, src)
    if not os.path.isdir(src):
        sys.exit("dossier absent : " + src)
    shutil.copytree(src, dst, symlinks=False, dirs_exist_ok=True, ignore=shutil.ignore_patterns("*.qmltypes"))

copy_tree("usr/lib/%s/qt6/plugins" % triplet, qt + "/plugins")
copy_tree("usr/lib/%s/qt6/qml" % triplet, qt + "/qml")
copy_tree("usr/share/qt6/resources", qt + "/resources")
os.makedirs(qt + "/locales", exist_ok=True)
for name in ("fr.pak", "en-US.pak"):
    shutil.copy(real(os.path.join(root, "usr/share/qt6/translations/qtwebengine_locales", name)), qt + "/locales/" + name)
os.makedirs(qt + "/libexec", exist_ok=True)
shutil.copy(real(os.path.join(root, "usr/lib/qt6/libexec/QtWebEngineProcess")), qt + "/libexec/QtWebEngineProcess")

def is_elf(path):
    with open(path, "rb") as f:
        return f.read(4) == b"\x7fELF"

def needed(path):
    out = subprocess.run(["readelf", "-d", path], capture_output=True, text=True, check=True).stdout
    return [l.split("[", 1)[1].split("]", 1)[0] for l in out.splitlines() if "(NEEDED)" in l]

queue = [os.path.join(d, f) for d, _, files in os.walk(dest) for f in files]
queue = [p for p in queue if not os.path.islink(p) and is_elf(p)]
done, missing = set(), set()

def add(name, optional=False):
    if name in done or match(name, SYSTEM):
        return
    done.add(name)
    for d in libdirs:
        src = real(os.path.join(d, name))
        if os.path.exists(src):
            folder = qt + ("/secours" if match(name, FALLBACK) else "/lib")
            os.makedirs(folder, exist_ok=True)
            shutil.copy(src, os.path.join(folder, name))
            queue.append(os.path.join(folder, name))
            return
    if not optional:
        missing.add(name)

# Modules NSS chargés à l'exécution (certificats, HTTPS)
for name in ("libsoftokn3.so", "libfreebl3.so", "libfreeblpriv3.so", "libnssckbi.so"):
    add(name, optional=True)
while queue:
    for name in needed(queue.pop()):
        add(name)

size = sum(os.path.getsize(os.path.join(d, f)) for d, _, files in os.walk(qt) for f in files)
print("Qt 6 embarqué : %d Mo" % (size // 1048576))
if missing:
    sys.exit("bibliothèques introuvables : " + " ".join(sorted(missing)))
