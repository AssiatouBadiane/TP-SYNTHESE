\# TP de synthèse : infrastructure SMARTTECH (glsi.lan)



Binôme : Assiatou Badiane et Ramatoulaye Diouf



Infrastructure automatisée pour la PME SMARTTECH : DHCP (Kea), DNS (BIND9),

SSH par clé, RDP, noVNC et partage de fichiers SMB (Windows et Samba),

avec provisionnement automatique et tests automatisés.



\## Architecture



| Machine   | Rôle                                   | Adresse                          |

|-----------|----------------------------------------|----------------------------------|

| PC-WIN    | Windows 11, partage `Direction`        | 192.168.56.1 (hôte uniquement)   |

| srv       | Kea, BIND9, SSH, xrdp, noVNC, Samba    | 192.168.56.10 (hôte uniquement) + carte en pont (Internet) |

| cli-linux | Client, lance les tests                | 192.168.56.50 (réservation Kea)  |



Domaine : `glsi.lan`. DNS : `192.168.56.10`.

Alias DNS : `fichiers` et `bureau`, qui pointent vers `srv`.



Règle absolue : Kea écoute uniquement sur `enp0s8` (hôte uniquement),

jamais sur la carte en pont.



\## Contenu du dépôt



| Chemin                    | Contenu                                      |

|---------------------------|----------------------------------------------|

| `config/kea-dhcp4.conf`   | DHCP (mot de passe remplacé par `CHANGEME`)  |

| `config/dns/`             | Zones `glsi.lan` directe et inverse, options |

| `config/sshd\_config`      | SSH, connexion par clé uniquement            |

| `config/smb.conf`         | Samba                                        |

| `config/vnc-xstartup`     | Bureau noVNC (XFCE)                          |

| `config/fstab-direction.txt` | Montage permanent de `Direction`          |

| `spec/matrice-droits.yaml`| Qui accède à quoi                            |

| `scripts/provision.py`    | Crée groupes, utilisateurs, comptes Samba, dossiers |

| `scripts/Setup-Share.ps1` | Crée le partage `Direction` sur PC-WIN       |

| `scripts/Reset-Share.ps1` | Remet PC-WIN en état                         |

| `tests/run-tests.sh`      | Tests automatisés, lancés depuis cli-linux   |

| `docs/`                   | Rapport PDF et captures                      |



\## Matrice des droits



| Utilisateur | Groupes          |

|-------------|------------------|

| bouki       | glsi             |

| toto        | glsi             |

| dg          | glsi, direction  |



| Partage     | Accès                                   |

|-------------|-----------------------------------------|

| `projets`   | groupe `glsi` en écriture               |

| `direction` | groupe `direction` en écriture, chiffrement exigé |

| `homes`     | chaque utilisateur accède à son dossier |



\## Sécurité



\- SMB3 minimum, SMBv1 désactivé (Windows et Samba)

\- Signature SMB obligatoire

\- Chiffrement exigé sur `direction`

\- Aucun accès invité

\- Samba limité au réseau hôte uniquement

\- SSH : mot de passe désactivé, clé obligatoire

\- Aucun mot de passe dans le dépôt : ils sont saisis au clavier ou stockés

&#x20; hors dépôt (`/root/.smbcred-direction`, droits 600)



\## Mise en place



\### 1. PC-WIN (PowerShell administrateur)



```powershell

Set-ExecutionPolicy -Scope Process Bypass

.\\scripts\\Setup-Share.ps1

Add-DnsClientNrptRule -Namespace ".glsi.lan" -NameServers "192.168.56.10"

```



Le mot de passe de `dg` est demandé au clavier.



\### 2. srv : provisionnement



```bash

sudo python3 scripts/provision.py matrice-droits.yaml

```



Le script est relançable : une deuxième exécution ne crée aucun doublon.

Les mots de passe Samba sont demandés uniquement pour les nouveaux comptes.



\### 3. srv : relancer noVNC après un redémarrage



```bash

vncserver :2 -localhost yes -geometry 1280x720

websockify -D --web=/usr/share/novnc/ 192.168.56.10:6080 127.0.0.1:5902

```



\### 4. Ajouter un utilisateur



Ajouter l'utilisateur dans `spec/matrice-droits.yaml`, puis relancer

`provision.py` et les tests.



\## Tests



Une seule commande depuis cli-linux :



```bash

./run-tests.sh

```



Elle vérifie : adresse et DNS reçus par DHCP, résolutions DNS, SSH par clé,

ports ouverts, chaque ligne de la matrice des droits (générée depuis le YAML),

refus de l'accès invité, chiffrement sur `direction`.



Preuve du chiffrement : `smbstatus` (AES-128-GCM sur `direction`) et capture

`tcpdump` avant/après dans `docs/captures/`. 

\## Remise en état de PC-WIN (fin de TP)



```powershell

.\\scripts\\Reset-Share.ps1

```



Supprime le partage, `dg`, le groupe, le dossier `C:\\Direction`, la règle NRPT

et les règles de pare-feu `TP-\*`. Il reste à remettre l'IP d'« Ethernet 2 » en

automatique :



```powershell

Remove-NetIPAddress -InterfaceAlias "Ethernet 2" -IPAddress 192.168.56.1 -Confirm:$false

Set-NetIPInterface -InterfaceAlias "Ethernet 2" -Dhcp Enabled

```

