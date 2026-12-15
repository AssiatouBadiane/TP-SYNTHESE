import os
import subprocess
import sys

import yaml

SPEC = sys.argv[1] if len(sys.argv) > 1 else "matrice-droits.yaml"
PWFILE = "/root/.provision-password"
DROITS = {"ecriture": "rwx", "lecture": "r-x"}


def sh(cmd, **kw):
    return subprocess.run(cmd, check=True, **kw)


def ok(cmd):
    r = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return r.returncode == 0


def main():
    if os.geteuid() != 0:
        sys.exit("Lancer avec sudo")
    with open(SPEC) as f:
        spec = yaml.safe_load(f)
    with open(PWFILE) as f:
        mdp = f.read().strip()

    for g in spec["groupes"]:
        if ok(["getent", "group", g]):
            print("groupe", g, ": existe deja")
        else:
            sh(["groupadd", g])
            print("groupe", g, ": cree")

    for u, info in spec["utilisateurs"].items():
        for g in info["groupes"]:
            if g not in spec["groupes"]:
                sys.exit("Groupe inconnu dans la matrice : " + g)
        if ok(["id", u]):
            print("utilisateur", u, ": existe deja")
        else:
            sh(["useradd", "-m", "-s", "/usr/sbin/nologin", u])
            print("utilisateur", u, ": cree")
        sh(["usermod", "-G", ",".join(info["groupes"]), u])
        if ok(["pdbedit", "-L", "-u", u]):
            print("compte samba", u, ": existe deja")
        else:
            sh(["smbpasswd", "-a", "-s", u], input=(mdp + "\n" + mdp + "\n").encode())
            print("compte samba", u, ": cree")

    for nom, p in spec["partages"].items():
        chemin = p["chemin"]
        os.makedirs(chemin, exist_ok=True)
        sh(["chown", "root:root", chemin])
        sh(["chmod", "2770", chemin])
        sh(["setfacl", "-b", chemin])
        for g, d in p["droits"].items():
            perm = DROITS[d]
            sh(["setfacl", "-m", "g:%s:%s,d:g:%s:%s" % (g, perm, g, perm), chemin])
        print("partage", nom, ":", chemin, "OK")


main()
