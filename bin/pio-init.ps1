#Requires -Version 5.1
<#
.SYNOPSIS
  PlatformIO project init + clangd / VS Code / compile_commands setup (Windows).

.EXAMPLE
  pio-init --board esp32dev
  pio-init --board esp32dev --project-dir Blinking_LED
  pio-init --board esp32dev --skip-compiledb
#>
[CmdletBinding()]
param(
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]] $Arguments
)

$ErrorActionPreference = 'Stop'

function Show-Usage {
  @"
Usage: pio-init [pio init options...]

Wrapper around ``pio init`` that, after a successful init:
  - writes .vscode/settings.json (clangd)
  - writes .clangd (ESP32 toolchain flags)
  - appends ignore entries to .gitignore
  - generates compile_commands.json via ``pio run -t compiledb``

Safe to re-run on the same project (idempotent): existing configs are
left untouched when unchanged; .gitignore entries are not duplicated.

Extra flag (not passed to pio):
  --skip-compiledb   Skip compile database generation

Examples:
  pio-init --board esp32dev
  pio-init --board esp32dev --project-dir Blinking_LED
"@
}

function Write-IfChanged {
  param(
    [Parameter(Mandatory = $true)][string] $Path,
    [Parameter(Mandatory = $true)][string] $Content
  )
  $dir = Split-Path -Parent $Path
  if ($dir -and -not (Test-Path -LiteralPath $dir)) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
  }
  $normalized = $Content -replace "`r`n", "`n"
  if (-not $normalized.EndsWith("`n")) {
    $normalized += "`n"
  }
  if (Test-Path -LiteralPath $Path) {
    $existing = (Get-Content -LiteralPath $Path -Raw) -replace "`r`n", "`n"
    if ($existing -eq $normalized) {
      return $false
    }
  }
  # utf8 no BOM
  $utf8 = New-Object System.Text.UTF8Encoding $false
  [System.IO.File]::WriteAllText($Path, $normalized, $utf8)
  return $true
}

$skipCompiledb = $false
$projectDirArg = $null
$pioArgs = New-Object System.Collections.Generic.List[string]

$i = 0
while ($i -lt $Arguments.Count) {
  $arg = $Arguments[$i]
  switch -Regex ($arg) {
    '^-h$|^--help$' {
      Show-Usage
      exit 0
    }
    '^--skip-compiledb$' {
      $skipCompiledb = $true
      $i++
    }
    '^--project-dir$' {
      if ($i + 1 -ge $Arguments.Count) {
        Write-Error 'pio-init: --project-dir requires a value'
        exit 2
      }
      $projectDirArg = $Arguments[$i + 1]
      $pioArgs.Add($arg) | Out-Null
      $pioArgs.Add($projectDirArg) | Out-Null
      $i += 2
    }
    '^--project-dir=(.+)$' {
      $projectDirArg = $Matches[1]
      $pioArgs.Add($arg) | Out-Null
      $i++
    }
    '^-d$' {
      if ($i + 1 -ge $Arguments.Count) {
        Write-Error 'pio-init: -d requires a value'
        exit 2
      }
      $projectDirArg = $Arguments[$i + 1]
      $pioArgs.Add($arg) | Out-Null
      $pioArgs.Add($projectDirArg) | Out-Null
      $i += 2
    }
    '^-d(.+)$' {
      $projectDirArg = $Matches[1]
      $pioArgs.Add($arg) | Out-Null
      $i++
    }
    default {
      $pioArgs.Add($arg) | Out-Null
      $i++
    }
  }
}

if ($projectDirArg) {
  $resolvedCandidate = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($projectDirArg)
  $parent = Split-Path -Parent $resolvedCandidate
  if (-not (Test-Path -LiteralPath $parent)) {
    Write-Error "pio-init: parent directory does not exist: $parent"
    exit 1
  }
  $projectDir = $resolvedCandidate
} else {
  $projectDir = (Get-Location).Path
}

$pioCmd = Get-Command pio -ErrorAction SilentlyContinue
if (-not $pioCmd) {
  Write-Error 'pio-init: pio not found on PATH'
  exit 1
}

if ($projectDirArg) {
  New-Item -ItemType Directory -Force -Path $projectDir | Out-Null
}

Write-Host 'pio-init: running pio init...'
& pio init @($pioArgs.ToArray())
if ($LASTEXITCODE -ne 0) {
  exit $LASTEXITCODE
}

if (-not (Test-Path -LiteralPath $projectDir)) {
  Write-Error "pio-init: project directory not found after init: $projectDir"
  exit 1
}
$projectDir = (Resolve-Path -LiteralPath $projectDir).Path

# Prefer forward slashes in config files (clangd / JSON-friendly on Windows)
$projectDirUnix = $projectDir -replace '\\', '/'
$pioHome = Join-Path $env:USERPROFILE '.platformio'
$pioHomeUnix = $pioHome -replace '\\', '/'
$toolchainRootUnix = "$pioHomeUnix/packages/toolchain-xtensa-esp32"

Write-Host "pio-init: configuring project at $projectDir"

$vscodeDir = Join-Path $projectDir '.vscode'
New-Item -ItemType Directory -Force -Path $vscodeDir | Out-Null

$settingsPath = Join-Path $vscodeDir 'settings.json'
$settingsContent = @"
{
  "clangd.arguments": [
    "--query-driver=${pioHomeUnix}/packages/toolchain-*/bin/*",
    "--compile-commands-dir=${projectDirUnix}"
  ],
  "clangd.onConfigChanged": "restart"
}
"@
if (Write-IfChanged -Path $settingsPath -Content $settingsContent) {
  Write-Host "pio-init: wrote $settingsPath"
} else {
  Write-Host "pio-init: unchanged $settingsPath"
}

$clangdPath = Join-Path $projectDir '.clangd'
$clangdContent = @"
CompileFlags:
  Add:
    - --target=xtensa-esp32-elf
    - -isystem
    - ${toolchainRootUnix}/xtensa-esp32-elf/include/c++/8.4.0
    - -isystem
    - ${toolchainRootUnix}/xtensa-esp32-elf/include/c++/8.4.0/xtensa-esp32-elf
    - -isystem
    - ${toolchainRootUnix}/xtensa-esp32-elf/include/c++/8.4.0/backward
    - -isystem
    - ${toolchainRootUnix}/lib/gcc/xtensa-esp32-elf/8.4.0/include
    - -isystem
    - ${toolchainRootUnix}/lib/gcc/xtensa-esp32-elf/8.4.0/include-fixed
    - -isystem
    - ${toolchainRootUnix}/xtensa-esp32-elf/sys-include
    - -isystem
    - ${toolchainRootUnix}/xtensa-esp32-elf/include
  Remove:
    - -m*
    - -fstrict-volatile-bitfields
    - -fno-tree-switch-conversion
    - -fno-jump-tables
  CompilationDatabase: .
"@
if (Write-IfChanged -Path $clangdPath -Content $clangdContent) {
  Write-Host "pio-init: wrote $clangdPath"
} else {
  Write-Host "pio-init: unchanged $clangdPath"
}

$gitignoreEntries = @(
  'compile_commands.json'
  '.clangd'
  '.cache'
  '.vscode/.browse.c_cpp.db*'
  '.vscode/c_cpp_properties.json'
  '.vscode/launch.json'
  '.vscode/ipch'
)

$gitignorePath = Join-Path $projectDir '.gitignore'
if (-not (Test-Path -LiteralPath $gitignorePath)) {
  New-Item -ItemType File -Path $gitignorePath | Out-Null
}

$existing = @(Get-Content -LiteralPath $gitignorePath -ErrorAction SilentlyContinue)
$toAppend = @()
foreach ($entry in $gitignoreEntries) {
  if ($existing -notcontains $entry) {
    $toAppend += $entry
  }
}

if ($toAppend.Count -gt 0) {
  $content = Get-Content -LiteralPath $gitignorePath -Raw -ErrorAction SilentlyContinue
  if ($null -eq $content) { $content = '' }
  if ($content.Length -gt 0 -and -not $content.EndsWith("`n")) {
    Add-Content -LiteralPath $gitignorePath -Value ''
  }
  if ($content.Trim().Length -gt 0) {
    Add-Content -LiteralPath $gitignorePath -Value ''
  }
  Add-Content -LiteralPath $gitignorePath -Value ($toAppend -join "`n")
  Write-Host "pio-init: updated $gitignorePath"
} else {
  Write-Host "pio-init: unchanged $gitignorePath"
}

if ($skipCompiledb) {
  Write-Host 'pio-init: skipping compiledb (--skip-compiledb)'
  Write-Host 'pio-init: done'
  exit 0
}

Write-Host 'pio-init: generating compile_commands.json (pio run -t compiledb)...'
& pio run -t compiledb --project-dir $projectDir
if ($LASTEXITCODE -ne 0) {
  exit $LASTEXITCODE
}

$compileDb = Join-Path $projectDir 'compile_commands.json'
if (-not (Test-Path -LiteralPath $compileDb)) {
  Write-Error "pio-init: warning: compile_commands.json was not created at $compileDb"
  exit 1
}

Write-Host 'pio-init: done'
