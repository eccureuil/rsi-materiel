[CmdletBinding()]
param(
  [switch]$Stop,
  [switch]$Rebuild
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$serverDir = Join-Path $root 'server'
$clientDir = Join-Path $root 'client'
$logsDir = Join-Path $serverDir 'storage\logs'
$serverPidFile = Join-Path $logsDir 'server.pid'
$clientPidFile = Join-Path $logsDir 'client.pid'
function LireEnv([string]$fichier, [string]$cle) {
  if (-not (Test-Path -LiteralPath $fichier)) { return $null }
  $ligne = Get-Content -LiteralPath $fichier | Where-Object { $_ -match "^\s*$cle\s*=" } | Select-Object -Last 1
  if (-not $ligne) { return $null }
  $valeur = ($ligne -split '=', 2)[1].Trim()
  if ($valeur.Length -ge 2 -and (($valeur.StartsWith('"') -and $valeur.EndsWith('"')) -or ($valeur.StartsWith("'") -and $valeur.EndsWith("'")))) {
    $valeur = $valeur.Substring(1, $valeur.Length - 2)
  }
  return $valeur
}

$serverPort = LireEnv (Join-Path $serverDir '.env') 'PORT'
if (-not $serverPort) { $serverPort = '3000' }
$clientPort = LireEnv (Join-Path $clientDir '.env') 'VITE_PREVIEW_PORT'
if (-not $clientPort) { $clientPort = '4173' }
if ($serverPort -notmatch '^\d+$' -or $clientPort -notmatch '^\d+$') { throw "Ports invalides dans les fichiers .env (PORT serveur, VITE_PREVIEW_PORT client)." }

function Message([string]$texte) {
  Write-Host "[RSI] $texte"
}

function LirePid([string]$fichier) {
  if (-not (Test-Path -LiteralPath $fichier)) { return 0 }
  $contenu = (Get-Content -LiteralPath $fichier -Raw).Trim()
  if ($contenu -notmatch '^\d+$') { return 0 }
  return [int]$contenu
}

function ProcessActif([int]$id) {
  if ($id -le 0) { return $false }
  $proc = Get-Process -Id $id -ErrorAction SilentlyContinue
  return ($null -ne $proc -and $proc.ProcessName -eq 'node')
}

function Arreter([string]$fichier, [string]$nom) {
  $id = LirePid $fichier
  if ((ProcessActif $id)) {
    Stop-Process -Id $id -Force -ErrorAction SilentlyContinue
    Message "$nom arrete (PID $id)."
  }
  if (Test-Path -LiteralPath $fichier) { Remove-Item -LiteralPath $fichier -Force }
}

function VerifierPnpm {
  if (-not (Get-Command pnpm -ErrorAction SilentlyContinue)) {
    throw "pnpm est introuvable dans le PATH (installer pnpm 12.16.1 ou activer Corepack)."
  }
}

function Installer([string]$dossier, [string]$nom) {
  Push-Location -LiteralPath $dossier
  try {
    Message "Installation des dependances : $nom"
    & pnpm install --frozen-lockfile
    if ($LASTEXITCODE -ne 0) { throw "Echec de l'installation de $nom." }
  }
  finally { Pop-Location }
}

function Construire([string]$dossier, [string]$nom) {
  Push-Location -LiteralPath $dossier
  try {
    Message "Build de production : $nom"
    & pnpm build
    if ($LASTEXITCODE -ne 0) { throw "Echec du build de $nom." }
  }
  finally { Pop-Location }
}

function Demarrer([string]$dossier, [string[]]$arguments, [string]$pidFile, [string]$outLog, [string]$errLog, [string]$nom) {
  $proc = Start-Process -FilePath 'node' -ArgumentList $arguments -WorkingDirectory $dossier -WindowStyle Hidden -PassThru -RedirectStandardOutput $outLog -RedirectStandardError $errLog
  $proc.Id | Set-Content -LiteralPath $pidFile
  Message "$nom demarre (PID $($proc.Id))."
}

function Attendre([string]$url, [string]$fichier, [string]$nom) {
  for ($i = 0; $i -lt 40; $i++) {
    Start-Sleep -Milliseconds 500
    $id = LirePid $fichier
    if (-not (ProcessActif $id)) { throw "$nom s'est arrete pendant le demarrage (voir les logs). " }
    try {
      $reponse = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 2
      if ($reponse.StatusCode -lt 400) {
        Message "$nom pret : $url"
        return
      }
    }
    catch {
    }
  }
  throw "$nom ne repond pas apres 20 secondes (voir les logs)."
}

if ($Stop) {
  Arreter $serverPidFile 'Serveur'
  Arreter $clientPidFile 'Client'
  return
}

New-Item -ItemType Directory -Path $logsDir -Force | Out-Null

Arreter $serverPidFile 'Serveur'
Arreter $clientPidFile 'Client'

VerifierPnpm

foreach ($item in @(@($serverDir, 'server'), @($clientDir, 'client'))) {
  if (-not (Test-Path -LiteralPath (Join-Path $item[0] 'node_modules'))) { Installer $item[0] $item[1] }
}

$serverBundle = Join-Path $serverDir 'dist\app.js'
$clientBundle = Join-Path $clientDir 'dist\index.html'
if ($Rebuild -or -not (Test-Path -LiteralPath $serverBundle)) { Construire $serverDir 'server' }
if ($Rebuild -or -not (Test-Path -LiteralPath $clientBundle)) { Construire $clientDir 'client' }

$env:NODE_ENV = 'production'

Demarrer $serverDir 'dist/app.js' $serverPidFile (Join-Path $logsDir 'server.out.log') (Join-Path $logsDir 'server.err.log') 'Serveur'
Demarrer $clientDir @('node_modules/vite/bin/vite.js', 'preview', '--port', "$clientPort", '--strictPort') $clientPidFile (Join-Path $logsDir 'client.out.log') (Join-Path $logsDir 'client.err.log') 'Client'

Attendre "http://localhost:$serverPort/api/health" $serverPidFile 'Serveur'
Attendre "http://localhost:$clientPort/" $clientPidFile 'Client'

Message "Application RSI disponible sur http://localhost:$clientPort"
Message "Logs : $logsDir"
