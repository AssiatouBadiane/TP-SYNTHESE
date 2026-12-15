#!/bin/bash
# run-tests.sh : tests automatises, a lancer depuis cli-linux
SRV=srv.glsi.lan
WIN=pc-win.glsi.lan
SSHU=${SSH_USER:-$USER}
ENCUSER=${ENCUSER:-dg}
PWFILE=${PWFILE:-$HOME/.test-password}
SSHO=(-o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new)
PASS=0; FAIL=0

ok() { echo "  [PASS] $1"; PASS=$((PASS+1)); }
ko() { echo "  [FAIL] $1"; FAIL=$((FAIL+1)); }
check() { local d=$1; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else ko "$d"; fi; }
refuse() { local d=$1; shift; if "$@" >/dev/null 2>&1; then ko "$d"; else ok "$d"; fi; }
port_open() { timeout 3 bash -c "exec 3<>/dev/tcp/$1/$2"; }

[ -r "$PWFILE" ] || { echo "Fichier $PWFILE absent"; exit 2; }
PW=$(head -n1 "$PWFILE")
LOCAL=$(mktemp); echo "test" > "$LOCAL"
CAS=$(mktemp)
trap 'rm -f "$LOCAL" "$CAS"' EXIT

SMBEXTRA=()
smb() {
  local u=$1 s=$2 cmd=$3 f="" out rc auth
  if [ -z "$u" ]; then
    auth=(-N)
  else
    f=$(mktemp)
    printf 'username=%s\npassword=%s\n' "$u" "$PW" > "$f"
    auth=(-A "$f")
  fi
  out=$(smbclient "//$SRV/$s" "${auth[@]}" "${SMBEXTRA[@]}" -c "$cmd" </dev/null 2>&1); rc=$?
  [ -n "$f" ] && rm -f "$f"
  [ $rc -eq 0 ] && ! grep -q NT_STATUS <<<"$out"
}

dns() {
  local out; out=$(dig +short +time=2 +tries=1 "$1" "$2" 2>/dev/null)
  if echo "$out" | grep -qF "$3"; then ok "DNS $2 $1 -> $3"; else ko "DNS $2 $1 -> $3 (obtenu : ${out:-rien})"; fi
}
rdns() {
  local out; out=$(dig +short +time=2 +tries=1 -x "$1" 2>/dev/null)
  if echo "$out" | grep -qF "$2"; then ok "DNS inverse $1 -> $2"; else ko "DNS inverse $1 -> $2 (obtenu : ${out:-rien})"; fi
}
conf() { ssh "${SSHO[@]}" "$SSHU@$SRV" "testparm -s 2>/dev/null | grep -Eq '$1'"; }

echo "== 1. DHCP =="
check "cli-linux a recu 192.168.56.50" bash -c "ip -4 -o addr | grep -q ' 192.168.56.50/'"
check "DNS 192.168.56.10 distribue" bash -c "resolvectl status 2>/dev/null | grep -q 192.168.56.10 || grep -q '^nameserver 192.168.56.10' /etc/resolv.conf"
check "domaine glsi.lan distribue" bash -c "grep -Eq '^(search|domain).*glsi.lan' /etc/resolv.conf || resolvectl status 2>/dev/null | grep -q glsi.lan"

echo "== 2. DNS =="
dns srv.glsi.lan A 192.168.56.10
dns pc-win.glsi.lan A 192.168.56.1
dns cli-linux.glsi.lan A 192.168.56.50
dns fichiers.glsi.lan CNAME srv.glsi.lan.
dns bureau.glsi.lan CNAME srv.glsi.lan.
rdns 192.168.56.10 srv.glsi.lan.
rdns 192.168.56.1 pc-win.glsi.lan.
rdns 192.168.56.50 cli-linux.glsi.lan.

echo "== 3. SSH =="
check "SSH par cle vers srv" ssh "${SSHO[@]}" -o PasswordAuthentication=no "$SSHU@$SRV" true
refuse "SSH sans cle refuse" ssh "${SSHO[@]}" -o PubkeyAuthentication=no "$SSHU@$SRV" true

echo "== 4. Ports =="
for p in 22 53 445 3389 6080; do check "srv : port $p ouvert" port_open "$SRV" "$p"; done
for p in 3306 8000 5902; do refuse "srv : port $p ferme depuis le reseau" port_open "$SRV" "$p"; done
check "pc-win : port 445 ouvert" port_open "$WIN" 445

echo "== 5. Configuration Samba =="
check "srv : SMB3 minimum" conf 'server min protocol = SMB3'
check "srv : signature obligatoire" conf 'server signing = (mandatory|required)'
check "srv : chiffrement exige (direction)" conf 'smb encrypt = (required|mandatory)'

echo "== 6. Matrice des droits (generee depuis le YAML) =="
ssh "${SSHO[@]}" "$SSHU@$SRV" 'python3 - matrice-droits.yaml' > "$CAS" <<'PY'
import sys, yaml
s = yaml.safe_load(open(sys.argv[1]))
for u, i in s["utilisateurs"].items():
    for nom, p in s["partages"].items():
        d = [p["droits"][g] for g in i["groupes"] if g in p["droits"]]
        att = "ecriture" if "ecriture" in d else ("lecture" if "lecture" in d else "aucun")
        print(u, nom, att)
    for v in s["utilisateurs"]:
        print(u, v, "ecriture" if u == v else "aucun")
PY
if [ ! -s "$CAS" ]; then
  ko "lecture de la matrice sur srv"
fi
while read -r u s att <&3; do
  f="t-$$"
  case $att in
    ecriture)
      if smb "$u" "$s" ls; then ok "$u lit $s"; else ko "$u lit $s"; fi
      if smb "$u" "$s" "put $LOCAL $f; rm $f"; then ok "$u ecrit dans $s"; else ko "$u ecrit dans $s"; fi ;;
    lecture)
      if smb "$u" "$s" ls; then ok "$u lit $s"; else ko "$u lit $s"; fi
      if smb "$u" "$s" "put $LOCAL $f"; then ko "$u ne doit pas ecrire dans $s"; smb "$u" "$s" "rm $f"; else ok "$u n'ecrit pas dans $s"; fi ;;
    *)
      if smb "$u" "$s" ls; then ko "$u refuse sur $s"; else ok "$u refuse sur $s"; fi ;;
  esac
done 3< "$CAS"

echo "== 7. Acces invite =="
for s in projets direction; do
  if smb "" "$s" ls; then ko "invite refuse sur $s"; else ok "invite refuse sur $s"; fi
done

echo "== 8. Chiffrement sur direction =="
echo "== 8. Chiffrement sur direction =="
SESS=$(mktemp)
CF=$(mktemp)
printf 'username=%s\npassword=%s\n' "$ENCUSER" "$PW" > "$CF"
( smbclient "//$SRV/direction" -A "$CF" -c "ls; ! sleep 10" </dev/null >/dev/null 2>&1 & )
sleep 3
ssh "${SSHO[@]}" "$SSHU@$SRV" "sudo smbstatus 2>/dev/null" > "$SESS" 2>&1
sleep 8
rm -f "$CF"
if grep -Eq 'AES-128-(GCM|CCM)|AES-256-(GCM|CCM)' "$SESS"; then ok "direction : session chiffree (AES)"; else ko "direction : session chiffree (AES)"; fi
rm -f "$SESS"
if smb "$ENCUSER" projets ls; then ok "projets accessible (temoin)"; else ko "projets accessible (temoin)"; fi
echo "== 9. Partage Windows monte =="
check "Direction monte depuis pc-win" grep -q "pc-win.glsi.lan/Direction.*cifs" /proc/mounts
check "Direction lisible" ls /mnt/direction

echo
echo "RESULTAT : $PASS reussis, $FAIL echecs"
[ "$FAIL" -eq 0 ]
