<#
.SYNOPSIS
  Downloads every student's repository for one CSC 124 assignment and builds
  an integrity summary (submissions, autosaves, biggest paste, spec header,
  namespace, canary), plus a JPlag similarity report if Java and JPlag are set up.

.EXAMPLE
  .\Get-Submissions.ps1 -Assignment week6 -Org CSC124-OL1A-SP27
  .\Get-Submissions.ps1 -Assignment final-project -Org CSC124-OL1A-SP27 -JPlagJar C:\tools\jplag.jar

.NOTES
  Needs: gh signed in as TGoetzUTF, and git.
  JPlag (optional): Java 25+ and the jplag-*-jar-with-dependencies.jar from
  https://github.com/jplag/JPlag/releases. Open the .jplag report at
  https://jplag.github.io/JPlag/ (it stays in your browser; nothing is uploaded).
  Works in Windows PowerShell 5.1 and PowerShell 7.
#>
param(
  [Parameter(Mandatory = $true)]
  [ValidateSet('week1-setup', 'week1', 'week2', 'week3', 'week4', 'week5', 'week6', 'final-project')]
  [string]$Assignment,

  [Parameter(Mandatory = $true)]
  [string]$Org,                      # e.g. CSC124-OL1A-SP27

  [string]$Term = 'SP27',            # spec codes look like 7W-W6-SP27
  [string]$OutDir = (Join-Path $HOME 'csc124-grading'),
  [string]$JPlagJar = '',            # path to the JPlag jar; leave empty to skip
  [switch]$SkipDownload              # reuse repos already downloaded
)

$ErrorActionPreference = 'Stop'

# ---- Per-assignment settings ------------------------------------------------
$Info = @{
  'week1-setup'   = @{ Folder = 'w1a-setup';        File = 'hello-world.cs'; Spec = 'W1S'; Canary = @() }
  'week1'         = @{ Folder = 'w1b-calculator';   File = 'Program.cs';     Spec = 'W1';  Canary = @('quokkaTotal') }
  'week2'         = @{ Folder = 'w2-boarding';      File = 'Program.cs';     Spec = 'W2';  Canary = @('tangerine') }
  'week3'         = @{ Folder = 'w3-entry-system';  File = 'Program.cs';     Spec = 'W3';  Canary = @('heronCount') }
  'week4'         = @{ Folder = 'w4-roster';        File = 'Program.cs';     Spec = 'W4';  Canary = @('ibisList') }
  'week5'         = @{ Folder = 'w5-animal-class';  File = 'Program.cs';     Spec = 'W5';  Canary = @('cobblestone') }
  'week6'         = @{ Folder = 'w6-ark-manager';   File = 'Program.cs';     Spec = 'W6';  Canary = @('marmotDeck') }
  'final-project' = @{ Folder = 'w7-final-project'; File = 'Program.cs';     Spec = 'W7';  Canary = @('narwhalTotal', 'harmonica') }
}
$cfg = $Info[$Assignment]
$specCode = "7W-$($cfg.Spec)-$Term"
$prefix = "csc124-$Assignment-"
# Other assignment names that start with this one (week1 vs week1-setup) must not match.
$otherPrefixes = @($Info.Keys | Where-Object { $_ -ne $Assignment -and $_.StartsWith("$Assignment-") } | ForEach-Object { "csc124-$_-" })

$work = Join-Path $OutDir $Assignment
$repoDir = Join-Path $work 'repos'
New-Item -ItemType Directory -Force -Path $repoDir | Out-Null

function Test-OurRepo([string]$name) {
  if (-not $name.StartsWith($prefix)) { return $false }
  foreach ($p in $otherPrefixes) { if ($name.StartsWith($p)) { return $false } }
  return $true
}

# ---- 1. Find and download the repositories ----------------------------------
if (-not $SkipDownload) {
  Write-Host "Looking for $prefix* repositories..." -ForegroundColor Cyan
  $found = @{}

  # Repos already in the class organization
  $orgRepos = (gh repo list $Org --limit 1000 --json nameWithOwner,name | Out-String | ConvertFrom-Json)
  foreach ($r in $orgRepos) { if (Test-OurRepo $r.name) { $found[$r.name] = $r.nameWithOwner } }

  # Repos still in a student's own account (submitted before they joined the org);
  # submit gives TGoetzUTF access to those.
  $collab = (gh api 'user/repos?affiliation=collaborator&per_page=100' --paginate --jq '.[] | .full_name' | Out-String)
  foreach ($full in ($collab -split "`r?`n" | Where-Object { $_ })) {
    $name = $full.Split('/')[1]
    if ((Test-OurRepo $name) -and -not $found.ContainsKey($name)) { $found[$name] = $full }
  }

  if ($found.Count -eq 0) { Write-Warning "No $prefix* repositories found in $Org or shared with you."; exit 1 }
  Write-Host "Found $($found.Count) repositories."

  foreach ($name in ($found.Keys | Sort-Object)) {
    $user = $name.Substring($prefix.Length)
    $dest = Join-Path $repoDir $user
    if (Test-Path (Join-Path $dest '.git')) {
      git -C $dest pull --quiet 2>$null | Out-Null
      Write-Host "  updated     $user"
    } else {
      gh repo clone $found[$name] $dest -- --quiet 2>$null | Out-Null
      Write-Host "  downloaded  $user"
    }
  }
}

# ---- 2. Look at each repository ---------------------------------------------
$rows = @()
foreach ($dir in (Get-ChildItem -Directory $repoDir | Sort-Object Name)) {
  $user = $dir.Name
  $path = $dir.FullName

  # Commit history: "@@date|subject" lines followed by --shortstat lines
  $log = git -C $path log --reverse --date=format:'%Y-%m-%d %H:%M' --format='@@%ad|%s' --shortstat 2>$null
  $commits = @(); $cur = $null
  foreach ($line in $log) {
    if ($line -like '@@*') {
      if ($cur) { $commits += $cur }
      $parts = $line.Substring(2).Split('|', 2)
      $cur = [pscustomobject]@{ Date = $parts[0]; Subject = $parts[1]; Insertions = 0 }
    } elseif ($cur -and $line -match '(\d+) insertion') {
      $cur.Insertions = [int]$Matches[1]
    }
  }
  if ($cur) { $commits += $cur }

  $submits   = @($commits | Where-Object { $_.Subject -like 'Submission:*' })
  $autosaves = @($commits | Where-Object { $_.Subject -like 'Autosave*' })
  $biggest   = $commits | Sort-Object Insertions -Descending | Select-Object -First 1
  $notes     = @($submits | ForEach-Object { if ($_.Subject -match ' - (.+)$') { $Matches[1] } }) -join ' | '

  # Main file checks
  $csFiles = @(Get-ChildItem -Path $path -Recurse -Include *.cs -File |
               Where-Object { $_.FullName -notmatch '[\\/](bin|obj|\.git)[\\/]' })
  $main = $csFiles | Where-Object { $_.Name -eq $cfg.File } | Select-Object -First 1
  if (-not $main) { $main = $csFiles | Select-Object -First 1 }
  $code = ''
  foreach ($f in $csFiles) { $code += (Get-Content -Raw -Path $f.FullName) + "`n" }
  $readme = Join-Path $path 'README.md'
  $all = $code
  if (Test-Path $readme) { $all += Get-Content -Raw -Path $readme }

  $specLine = ''
  if ($main) {
    $hit = Select-String -Path $main.FullName -Pattern 'Spec:\s*(\S+)' | Select-Object -First 1
    if ($hit) { $specLine = $hit.Matches[0].Groups[1].Value }
  }
  $canaryHits = @($cfg.Canary | Where-Object { $all -match [regex]::Escape($_) })

  $rows += [pscustomobject][ordered]@{
    Student          = $user
    Author           = (git -C $path log -1 --format='%an' 2>$null)
    Submits          = $submits.Count
    Autosaves        = $autosaves.Count
    FirstCommit      = $(if ($commits.Count) { $commits[0].Date } else { '' })
    LastCommit       = $(if ($commits.Count) { $commits[-1].Date } else { '' })
    BiggestJump      = $(if ($biggest) { $biggest.Insertions } else { 0 })
    BiggestJumpWhen  = $(if ($biggest) { "$($biggest.Date) $($biggest.Subject)" } else { '' })
    SpecOK           = $(if ($specLine -eq $specCode) { 'yes' } elseif ($specLine) { "WRONG: $specLine" } else { 'MISSING' })
    Namespace        = $(if ($code -match '(?m)^\s*namespace\s') { 'YES' } else { '' })
    Canary           = ($canaryHits -join ', ')
    CsFiles          = $csFiles.Count
    SubmitNotes      = $notes
  }
}

$csv = Join-Path $work 'summary.csv'
$rows | Export-Csv -NoTypeInformation -Path $csv
$rows | Format-Table Student, Submits, Autosaves, BiggestJump, SpecOK, Namespace, Canary -AutoSize | Out-String -Width 250 | Write-Host
Write-Host "Full summary: $csv" -ForegroundColor Green
Write-Host 'What to look at: Submits of 1, a BiggestJump of a couple hundred lines with few autosaves before it,'
Write-Host 'SpecOK not "yes", Namespace YES, or any Canary hit. See section 3 of the AI integrity guide.'

# ---- 3. JPlag similarity report (optional) -----------------------------------
if (-not $JPlagJar) {
  Write-Host "`nSkipping JPlag (no -JPlagJar given)." -ForegroundColor Yellow
  exit 0
}
if (-not (Test-Path $JPlagJar)) { Write-Warning "JPlag jar not found: $JPlagJar"; exit 1 }

$sub  = Join-Path $work 'jplag-submissions'
$base = Join-Path $work 'jplag-basecode'
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $sub, $base
New-Item -ItemType Directory -Force -Path $sub, $base | Out-Null

foreach ($dir in (Get-ChildItem -Directory $repoDir)) {
  $dest = Join-Path $sub $dir.Name
  New-Item -ItemType Directory -Force -Path $dest | Out-Null
  Get-ChildItem -Path $dir.FullName -Recurse -Include *.cs -File |
    Where-Object { $_.FullName -notmatch '[\\/](bin|obj|\.git)[\\/]' } |
    ForEach-Object { Copy-Item $_.FullName (Join-Path $dest $_.Name) }
}

# The starter file is the shared "base code", so matching starter lines don't count.
$starterUrl = "repos/TGoetzUTF/coder-deployment/contents/workspace-templates/$($cfg.Folder)/starter/$($cfg.File)"
$baseArgs = @()
try {
  $starter = (gh api $starterUrl -H 'Accept: application/vnd.github.raw+json' | Out-String)
  if ($LASTEXITCODE -eq 0 -and $starter.Trim()) {
    Set-Content -Path (Join-Path $base $cfg.File) -Value $starter -Encoding UTF8
    $baseArgs = @('-bc', $base)
  }
} catch { }
if (-not $baseArgs) { Write-Warning 'Could not download the starter file; running JPlag without base code.' }

$report = Join-Path $work "jplag-$Assignment"
Remove-Item -Force -ErrorAction SilentlyContinue "$report.jplag", "$report.zip"
Write-Host "`nRunning JPlag..." -ForegroundColor Cyan
& java -jar $JPlagJar -l csharp @baseArgs -r $report $sub
Write-Host "Open the report file ($report.jplag, or .zip from older JPlag versions) at https://jplag.github.io/JPlag/ and look at the highest-similarity pairs." -ForegroundColor Green
