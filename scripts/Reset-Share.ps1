@'
#Requires -RunAsAdministrator
# Reset-Share.ps1 : remet le PC Windows en etat (relancable sans erreur)
$ErrorActionPreference = "Continue"
$Dossier = "C:\Direction"
$Groupe  = "Direction"
$User    = "dg"

# 1. Partage SMB
if (Get-SmbShare -Name $Groupe -ErrorAction SilentlyContinue) {
    Remove-SmbShare -Name $Groupe -Force
    Write-Host "Partage $Groupe : supprime"
} else { Write-Host "Partage $Groupe : deja absent" }

# 2. Dossier
if (Test-Path $Dossier) {
    Remove-Item $Dossier -Recurse -Force
    Write-Host "Dossier $Dossier : supprime"
} else { Write-Host "Dossier $Dossier : deja absent" }

# 3. Utilisateur
if (Get-LocalUser -Name $User -ErrorAction SilentlyContinue) {
    Remove-LocalUser -Name $User
    Write-Host "Utilisateur $User : supprime"
} else { Write-Host "Utilisateur $User : deja absent" }

# 4. Groupe
if (Get-LocalGroup -Name $Groupe -ErrorAction SilentlyContinue) {
    Remove-LocalGroup -Name $Groupe
    Write-Host "Groupe $Groupe : supprime"
} else { Write-Host "Groupe $Groupe : deja absent" }

# 5. Regles pare-feu du TP
foreach ($r in "TP-SMB-HostOnly", "TP-ICMP-HostOnly") {
    if (Get-NetFirewallRule -DisplayName $r -ErrorAction SilentlyContinue) {
        Remove-NetFirewallRule -DisplayName $r
        Write-Host "Regle $r : supprimee"
    } else { Write-Host "Regle $r : deja absente" }
}

# 6. Regle NRPT .glsi.lan
$nrpt = Get-DnsClientNrptRule | Where-Object { $_.Namespace -contains ".glsi.lan" }
if ($nrpt) {
    $nrpt | Remove-DnsClientNrptRule -Force
    Write-Host "Regle NRPT .glsi.lan : supprimee"
} else { Write-Host "Regle NRPT : deja absente" }

# 7. IP statique de Ethernet 2 (retour a la configuration automatique)
$ip = Get-NetIPAddress -InterfaceAlias "Ethernet 2" -IPAddress "192.168.56.1" -ErrorAction SilentlyContinue
if ($ip) {
    Remove-NetIPAddress -InterfaceAlias "Ethernet 2" -IPAddress "192.168.56.1" -Confirm:$false
    Set-NetIPInterface -InterfaceAlias "Ethernet 2" -Dhcp Enabled
    Write-Host "IP 192.168.56.1 : retiree, DHCP reactive"
} else { Write-Host "IP 192.168.56.1 : deja retiree" }
Write-Host "Remise en etat terminee."
'@ | Set-Content scripts\Reset-Share.ps1 -Encoding utf8