#Requires -RunAsAdministrator
$Dossier = "C:\Direction"
$Groupe  = "Direction"
$User    = "dg"

New-Item -ItemType Directory -Path $Dossier -Force | Out-Null

if (-not (Get-LocalGroup -Name $Groupe -ErrorAction SilentlyContinue)) {
    New-LocalGroup -Name $Groupe -Description "Direction SMARTTECH" | Out-Null
}
if (-not (Get-LocalUser -Name $User -ErrorAction SilentlyContinue)) {
    $pwd = Read-Host "Mot de passe pour $User" -AsSecureString
    New-LocalUser -Name $User -Password $pwd -PasswordNeverExpires | Out-Null
}
if (-not (Get-LocalGroupMember -Group $Groupe -Member $User -ErrorAction SilentlyContinue)) {
    Add-LocalGroupMember -Group $Groupe -Member $User
}

Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force

if (-not (Get-SmbShare -Name $Groupe -ErrorAction SilentlyContinue)) {
    New-SmbShare -Name $Groupe -Path $Dossier -FullAccess $Groupe | Out-Null
}

icacls $Dossier /inheritance:r | Out-Null
icacls $Dossier /grant "${Groupe}:(OI)(CI)M" "*S-1-5-32-544:(OI)(CI)F" | Out-Null
Write-Host "Partage \\$env:COMPUTERNAME\$Groupe pret."
